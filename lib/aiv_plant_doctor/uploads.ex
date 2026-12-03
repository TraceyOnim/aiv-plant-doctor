defmodule AivPlantDoctor.Uploads do
  @moduledoc """
  Validates consented plant images and stores them through a private storage adapter.
  """

  alias AivPlantDoctor.Repo
  alias AivPlantDoctor.Uploads.ImageUpload

  @max_bytes 5_242_880
  @max_dimension 10_000
  @max_pixels 40_000_000
  @png_signature <<137, 80, 78, 71, 13, 10, 26, 10>>
  @jpeg_soi <<255, 216>>
  @jpeg_eoi <<255, 217>>
  @jpeg_sof_markers [0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF]

  def store_image(%Plug.Upload{path: path}, consent) when consent in [true, "true"] do
    with {:ok, file_info} <- File.stat(path),
         true <- file_info.type == :regular || {:error, :invalid_image},
         true <- file_info.size <= @max_bytes || {:error, :file_too_large},
         {:ok, contents} <- File.read(path),
         true <- byte_size(contents) <= @max_bytes || {:error, :file_too_large},
         {:ok, content_type, extension} <- validate_image(contents),
         {:ok, storage} <- storage_config() do
      persist_image(storage, contents, content_type, extension)
    else
      false -> {:error, :invalid_image}
      {:error, :enoent} -> {:error, :invalid_image}
      {:error, :eacces} -> {:error, :invalid_image}
      {:error, :invalid_image} -> {:error, :invalid_image}
      {:error, :file_too_large} -> {:error, :file_too_large}
      {:error, :storage_unconfigured} -> {:error, :storage_unconfigured}
      {:error, reason} -> {:error, {:file_read_failed, reason}}
    end
  end

  def store_image(%Plug.Upload{}, _consent), do: {:error, :consent_required}
  def store_image(_upload, _consent), do: {:error, :invalid_image}

  def get_image(id, access_token) when is_binary(id) and is_binary(access_token) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %ImageUpload{} = image_upload <- Repo.get(ImageUpload, uuid),
         :ok <- authorize_access(image_upload, access_token),
         {:ok, storage} <- storage_config(),
         {:ok, contents} <- storage.adapter.get(image_upload.storage_key, storage.opts),
         true <-
           byte_size(contents) == image_upload.byte_size || {:error, :corrupt_storage_object} do
      {:ok, image_upload, contents}
    else
      :error -> {:error, :not_found}
      nil -> {:error, :not_found}
      {:error, :storage_unconfigured} -> {:error, :storage_unconfigured}
      {:error, :not_found} -> {:error, :not_found}
      {:error, reason} -> {:error, {:storage_error, reason}}
    end
  end

  def get_image(_id, _access_token), do: {:error, :not_found}

  defp authorize_access(image_upload, access_token) when byte_size(access_token) == 43 do
    token_hash = :crypto.hash(:sha256, access_token) |> Base.encode16(case: :lower)

    if Plug.Crypto.secure_compare(image_upload.access_token_hash, token_hash) do
      :ok
    else
      {:error, :not_found}
    end
  end

  defp authorize_access(_image_upload, _access_token), do: {:error, :not_found}

  defp storage_config do
    case Application.get_env(:aiv_plant_doctor, :image_storage) do
      [adapter: adapter, opts: opts] when is_atom(adapter) and is_list(opts) ->
        {:ok, %{adapter: adapter, opts: opts}}

      _ ->
        {:error, :storage_unconfigured}
    end
  end

  defp persist_image(storage, contents, content_type, extension) do
    id = Ecto.UUID.generate()
    storage_key = "#{id}.#{extension}"
    access_token = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)

    with :ok <- storage.adapter.put(storage_key, contents, content_type, storage.opts) do
      attrs = %{
        id: id,
        storage_key: storage_key,
        content_type: content_type,
        byte_size: byte_size(contents),
        access_token_hash: :crypto.hash(:sha256, access_token) |> Base.encode16(case: :lower),
        consented_at: DateTime.utc_now() |> DateTime.truncate(:second)
      }

      case %ImageUpload{} |> ImageUpload.changeset(attrs) |> Repo.insert() do
        {:ok, image_upload} ->
          {:ok, image_upload, access_token}

        {:error, changeset} ->
          case storage.adapter.delete(storage_key, storage.opts) do
            :ok -> {:error, changeset}
            {:error, reason} -> {:error, {:storage_cleanup_failed, reason}}
          end
      end
    else
      {:error, reason} -> {:error, {:storage_error, reason}}
    end
  end

  defp validate_image(<<@png_signature, rest::binary>>) do
    if valid_png_chunks?(rest, true, false, false) do
      {:ok, "image/png", "png"}
    else
      {:error, :invalid_image}
    end
  end

  defp validate_image(<<@jpeg_soi, rest::binary>>) do
    if valid_jpeg_segments?(rest, false) do
      {:ok, "image/jpeg", "jpg"}
    else
      {:error, :invalid_image}
    end
  end

  defp validate_image(_contents), do: {:error, :invalid_image}

  defp valid_png_chunks?(
         <<length::unsigned-big-32, type::binary-size(4), rest::binary>>,
         first?,
         idat?,
         dimensions?
       ) do
    if length <= @max_bytes and byte_size(rest) >= length + 4 do
      <<data::binary-size(^length), crc::unsigned-big-32, remaining::binary>> = rest

      with true <- :erlang.crc32(type <> data) == crc,
           {:ok, idat?, dimensions?} <- validate_png_chunk(type, data, first?, idat?, dimensions?) do
        if type == "IEND" do
          length == 0 and idat? and dimensions? and remaining == <<>>
        else
          valid_png_chunks?(remaining, false, idat?, dimensions?)
        end
      else
        _ -> false
      end
    else
      false
    end
  end

  defp valid_png_chunks?(_contents, _first?, _idat?, _dimensions?), do: false

  defp validate_png_chunk("IHDR", data, true, false, false) when byte_size(data) == 13 do
    <<width::unsigned-big-32, height::unsigned-big-32, bit_depth, color_type, compression, filter,
      interlace>> = data

    valid_format? =
      bit_depth in [1, 2, 4, 8, 16] and color_type in [0, 2, 3, 4, 6] and compression == 0 and
        filter == 0 and interlace in [0, 1] and valid_bit_depth?(bit_depth, color_type)

    {:ok, false, valid_dimensions?(width, height) and valid_format?}
  end

  defp validate_png_chunk("IHDR", _data, _first?, _idat?, _dimensions?),
    do: {:error, :invalid_image}

  defp validate_png_chunk("IDAT", data, false, _idat?, true) when byte_size(data) > 0,
    do: {:ok, true, true}

  defp validate_png_chunk("IDAT", _data, _first?, _idat?, _dimensions?),
    do: {:error, :invalid_image}

  defp validate_png_chunk("IEND", <<>>, false, true, true), do: {:ok, true, true}

  defp validate_png_chunk("IEND", _data, _first?, _idat?, _dimensions?),
    do: {:error, :invalid_image}

  defp validate_png_chunk("PLTE", _data, false, false, true), do: {:ok, false, true}

  defp validate_png_chunk(<<first, _::binary>>, _data, false, idat?, dimensions?)
       when first in ?a..?z,
       do: {:ok, idat?, dimensions?}

  defp validate_png_chunk(_type, _data, _first?, _idat?, _dimensions?),
    do: {:error, :invalid_image}

  defp valid_bit_depth?(depth, 0), do: depth in [1, 2, 4, 8, 16]
  defp valid_bit_depth?(depth, 2), do: depth in [8, 16]
  defp valid_bit_depth?(depth, 3), do: depth in [1, 2, 4, 8]
  defp valid_bit_depth?(depth, 4), do: depth in [8, 16]
  defp valid_bit_depth?(depth, 6), do: depth in [8, 16]

  defp valid_jpeg_segments?(<<0xFF, marker, rest::binary>>, dimensions?) do
    cond do
      marker in [0x01] or marker in 0xD0..0xD7 ->
        valid_jpeg_segments?(rest, dimensions?)

      marker == 0xDA ->
        case jpeg_segment(rest) do
          {:ok, _scan_header, scan_data} ->
            dimensions? and byte_size(scan_data) >= 2 and
              binary_part(scan_data, byte_size(scan_data) - 2, 2) == @jpeg_eoi

          :error ->
            false
        end

      marker == 0xD9 ->
        false

      true ->
        case jpeg_segment(rest) do
          {:ok, segment, remaining} ->
            case jpeg_frame_dimensions(marker, segment) do
              {:ok, width, height} ->
                valid_dimensions?(width, height) and valid_jpeg_segments?(remaining, true)

              :not_frame ->
                valid_jpeg_segments?(remaining, dimensions?)

              :error ->
                false
            end

          :error ->
            false
        end
    end
  end

  defp valid_jpeg_segments?(_rest, _dimensions?), do: false

  defp jpeg_segment(<<length::unsigned-big-16, rest::binary>>) when length >= 2 do
    segment_size = length - 2

    if byte_size(rest) >= segment_size do
      <<segment::binary-size(^segment_size), remaining::binary>> = rest
      {:ok, segment, remaining}
    else
      :error
    end
  end

  defp jpeg_segment(_rest), do: :error

  defp jpeg_frame_dimensions(
         marker,
         <<_precision, height::unsigned-big-16, width::unsigned-big-16, _::binary>>
       )
       when marker in @jpeg_sof_markers,
       do: {:ok, width, height}

  defp jpeg_frame_dimensions(marker, _segment) when marker in @jpeg_sof_markers, do: :error
  defp jpeg_frame_dimensions(_marker, _segment), do: :not_frame

  defp valid_dimensions?(width, height) do
    width > 0 and height > 0 and width <= @max_dimension and height <= @max_dimension and
      width * height <= @max_pixels
  end
end
