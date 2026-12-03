defmodule AivPlantDoctor.Uploads.Storage do
  @moduledoc """
  Adapter contract for private image storage.

  Production S3-compatible storage can implement these callbacks without
  changing upload validation or metadata persistence.
  """

  @callback put(
              key :: String.t(),
              contents :: binary(),
              content_type :: String.t(),
              opts :: keyword()
            ) ::
              :ok | {:error, term()}
  @callback get(key :: String.t(), opts :: keyword()) ::
              {:ok, binary()} | {:error, term()}
  @callback delete(key :: String.t(), opts :: keyword()) :: :ok | {:error, term()}
end
