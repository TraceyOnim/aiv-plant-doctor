defmodule AivPlantDoctor.Uploads.Storage.Local do
  @behaviour AivPlantDoctor.Uploads.Storage

  @impl true
  def put(key, contents, _content_type, opts) do
    with {:ok, path} <- storage_path(key, opts),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.chmod(Path.dirname(path), 0o700),
         :ok <- File.write(path, contents, [:binary, :exclusive]) do
      case File.chmod(path, 0o600) do
        :ok ->
          :ok

        {:error, reason} ->
          case File.rm(path) do
            :ok ->
              {:error, {:file_permission_failed, reason}}

            {:error, cleanup_reason} ->
              {:error, {:file_permission_and_cleanup_failed, reason, cleanup_reason}}
          end
      end
    end
  end

  @impl true
  def get(key, opts) do
    with {:ok, path} <- storage_path(key, opts) do
      File.read(path)
    end
  end

  @impl true
  def delete(key, opts) do
    with {:ok, path} <- storage_path(key, opts) do
      case File.rm(path) do
        :ok -> :ok
        {:error, :enoent} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end
  end

  defp storage_path(key, opts) do
    directory = Keyword.fetch!(opts, :directory)

    if Path.basename(key) == key and key =~ ~r/\A[0-9a-f-]+\.(jpg|png)\z/ do
      {:ok, Path.join(directory, key)}
    else
      {:error, :invalid_storage_key}
    end
  end
end
