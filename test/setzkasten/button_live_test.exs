defmodule Setzkasten.ButtonLiveTest do
  use ExUnit.Case, async: true
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  @endpoint Setzkasten.Dev.Endpoint

  defmodule SettlingLive do
    use Phoenix.LiveView
    use Setzkasten

    def mount(_params, _session, socket),
      do: {:ok, assign(socket, confirm: "Wirklich?", alert: "Noch nicht.", done: nil)}

    def render(assigns) do
      ~H"""
      <.button id="ask" phx-click="done" phx-value-by="ask" confirm={@confirm}>Fertig</.button>
      <.button id="warn" phx-click="done" phx-value-by="warn" alert={@alert}>Fertig</.button>
      <.button id="settle" phx-click="settle">Klären</.button>
      <p :if={@done} id="done">{@done}</p>
      """
    end

    def handle_event("settle", _, socket),
      do: {:noreply, assign(socket, confirm: nil, alert: nil)}

    def handle_event("done", %{"by" => by}, socket), do: {:noreply, assign(socket, done: by)}
  end

  setup do
    {:ok, view, _} = live_isolated(build_conn(), SettlingLive)
    view |> element("#settle") |> render_click()
    %{view: view}
  end

  # LiveView re-renders a caller's unchanged attributes no more; the click still has to change.
  test "a button that stops asking clicks straight through", %{view: view} do
    refute has_element?(view, "#ask[aria-haspopup]")
    assert view |> element("#ask") |> render_click() =~ ~s(<p id="done">ask</p>)
  end

  test "a button that stops alerting clicks straight through", %{view: view} do
    refute has_element?(view, "#warn[aria-haspopup]")
    assert view |> element("#warn") |> render_click() =~ ~s(<p id="done">warn</p>)
  end
end
