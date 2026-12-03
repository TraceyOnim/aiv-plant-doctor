defmodule AivPlantDoctorWeb.KnowledgeController do
  use AivPlantDoctorWeb, :controller

  alias AivPlantDoctor.Knowledge

  def search(conn, params) do
    case Knowledge.search_knowledge(params) do
      {:ok, result} ->
        json(conn, %{
          outcome: Atom.to_string(result.outcome),
          message: outcome_message(result.outcome),
          results: result.results
        })

      {:error, :invalid_params} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          error: %{
            code: "invalid_search_parameters",
            detail: "Use text values of at most 120 characters for query, crop, and condition."
          }
        })
    end
  end

  defp outcome_message(:uncertain),
    do:
      "No reviewed support matched. This is not a diagnosis; collect more observations or consult an extension officer."

  defp outcome_message(:no_results), do: "No supported knowledge is available yet."
  defp outcome_message(:found), do: nil
end
