defmodule Setzkasten.Dev.CatalogLive do
  @moduledoc false
  use Phoenix.LiveView
  use Setzkasten
  alias Setzkasten.Dev.Pages

  @pages [
    {"", Pages.Index},
    {"foundations", Pages.Foundations},
    {"icons", Pages.IconsPage},
    {"actions", Pages.ActionsPage},
    {"forms", Pages.FormsPage},
    {"feedback", Pages.FeedbackPage},
    {"layout", Pages.LayoutPage},
    {"tables", Pages.TablesPage},
    {"values", Pages.ValuesPage},
    {"navigation", Pages.NavigationPage},
    {"overlays", Pages.OverlaysPage},
    {"delights", Pages.DelightsPage},
    {"shell", Pages.ShellPage}
  ]

  @basket [{1, "Äpfel"}, {2, "Hafermilch"}, {3, "Kaffee"}, {4, "Spülmittel"}]
  @payees [
    {"krume", "Bäckerei Krume", false, false},
    {"frisch", "Supermarkt Frisch", false, true},
    {"stadtwerke", "Stadtwerke", false, false},
    {"nord", "Tankstelle Nord mit sehr langem Namen aus dem Kontoauszug", false, true},
    {"paypal", "PayPal Europe", true, false}
  ]

  def pages, do: @pages

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> allow_upload(:statement, accept: ~w(.csv .pdf), max_entries: 1, max_file_size: 5_000_000)
     |> assign(
       view: "list",
       deleted: 0,
       level: 0,
       cover: nil,
       trip: "🏖️ Urlaub",
       trip_typed: "🏖️ Urlaub",
       picked: [],
       payee: nil,
       payees_picking: false,
       payees_picked: [],
       scheduled_open: false,
       month: 11,
       sort: "date",
       basket: @basket,
       payees: @payees,
       payee_shown: "krume",
       payee_checked: ["krume", "stadtwerke"],
       edit_name: "Bäckerei Krume",
       editing_name: false,
       envelopes: Setzkasten.Dev.Data.envelope_groups(),
       combo: to_form(%{"category" => "groceries"}, as: :booking),
       form: Pages.FormsPage.build_form(%{})
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    slug = params["page"] || ""

    {slug, module} = List.keyfind(@pages, slug, 0) || hd(@pages)

    {:noreply,
     assign(socket,
       slug: slug,
       page: module,
       page_title: module.title(),
       range: params["r"] || "1y",
       year: year_param(params["y"]),
       depot: params["d"] || "all"
     )}
  end

  @impl true
  def handle_event("view", %{"value" => view}, socket), do: {:noreply, assign(socket, view: view)}

  def handle_event("sort", %{"by" => by}, socket), do: {:noreply, assign(socket, sort: by)}

  def handle_event("delete", params, socket) do
    {:noreply,
     socket
     |> update(:deleted, &(&1 + 1))
     |> put_flash(:info, "Gelöscht (Demo): #{params["title"] || "Eintrag"}")}
  end

  def handle_event("validate", %{"expense" => params}, socket) do
    {:noreply, assign(socket, form: Pages.FormsPage.build_form(params, :validate))}
  end

  def handle_event("save", %{"expense" => params}, socket) do
    {:noreply, assign(socket, form: Pages.FormsPage.build_form(params, :validate))}
  end

  def handle_event("value-up", _params, socket), do: {:noreply, update(socket, :level, &(&1 + 1))}

  def handle_event("value-down", _params, socket),
    do: {:noreply, update(socket, :level, &(&1 - 1))}

  def handle_event("save-demo", _params, socket), do: {:noreply, push_saved(socket, "demo-save")}

  def handle_event("combo", %{"booking" => params}, socket),
    do: {:noreply, assign(socket, combo: to_form(params, as: :booking))}

  def handle_event("pick", %{"id" => id}, socket) do
    {:noreply, update(socket, :picked, &if(id in &1, do: List.delete(&1, id), else: &1 ++ [id]))}
  end

  def handle_event("basket_check", %{"id" => id}, socket),
    do: {:noreply, update(socket, :basket, &List.keydelete(&1, id, 0))}

  def handle_event("payee_show", %{"id" => id}, socket),
    do: {:noreply, assign(socket, payee_shown: id)}

  def handle_event("payee_check", %{"id" => id}, socket) do
    {:noreply,
     update(socket, :payee_checked, &if(id in &1, do: List.delete(&1, id), else: &1 ++ [id]))}
  end

  def handle_event("edit_name", _params, socket),
    do: {:noreply, assign(socket, editing_name: true)}

  def handle_event("cancel_edit_name", _params, socket),
    do: {:noreply, assign(socket, editing_name: false)}

  def handle_event("save_name", %{"name" => name}, socket) do
    name = String.trim(name)
    name = if name == "", do: socket.assigns.edit_name, else: name
    {:noreply, assign(socket, edit_name: name, editing_name: false)}
  end

  def handle_event("basket_reset", _params, socket),
    do: {:noreply, assign(socket, basket: @basket)}

  def handle_event("move_envelope_group", %{"id" => id, "index" => index}, socket),
    do:
      {:noreply,
       update(socket, :envelopes, &Setzkasten.Dev.Data.move_envelope_group(&1, id, index))}

  def handle_event("move_envelope", %{"id" => id, "section" => section, "index" => index}, socket) do
    {:noreply,
     update(socket, :envelopes, &Setzkasten.Dev.Data.move_envelope(&1, id, section, index))}
  end

  def handle_event("envelope", %{"name" => name}, socket),
    do: {:noreply, put_flash(socket, :info, "Hier öffnet die App „#{name}“ (Demo).")}

  def handle_event("clear_picked", _params, socket), do: {:noreply, assign(socket, picked: [])}

  def handle_event("payees_pick", _params, socket),
    do:
      {:noreply,
       assign(socket, payees_picking: !socket.assigns.payees_picking, payees_picked: [])}

  def handle_event("payees_toggle", %{"id" => id}, socket) do
    {:noreply,
     update(socket, :payees_picked, &if(id in &1, do: List.delete(&1, id), else: &1 ++ [id]))}
  end

  def handle_event("step_month", %{"months" => months}, socket),
    do: {:noreply, update(socket, :month, &((&1 + months) |> max(1) |> min(12)))}

  def handle_event("toggle_scheduled", _params, socket),
    do: {:noreply, update(socket, :scheduled_open, &(!&1))}

  def handle_event("payees_show", %{"id" => id}, socket),
    do: {:noreply, assign(socket, payee: id)}

  def handle_event("payees_back", _params, socket), do: {:noreply, assign(socket, payee: nil)}

  def handle_event("booking_closed", _params, socket),
    do: {:noreply, put_flash(socket, :info, "Dialog geschlossen (Demo).")}

  def handle_event("statement", _params, socket), do: {:noreply, socket}

  def handle_event("cancel_statement", %{"ref" => ref}, socket),
    do: {:noreply, cancel_upload(socket, :statement, ref)}

  def handle_event("open_cover", %{"cell" => cell}, socket),
    do: {:noreply, assign(socket, cover: cell)}

  def handle_event("cover_closed", _params, socket), do: {:noreply, assign(socket, cover: nil)}

  def handle_event("cover", %{"from" => from}, socket) do
    {:noreply,
     socket
     |> assign(cover: nil)
     |> put_toast("Aus „#{from}“ gedeckt (Demo).",
       action: "Rückgängig",
       on_action: Phoenix.LiveView.JS.push("toast", value: %{kind: "uncovered"})
     )}
  end

  def handle_event("rename_trip", params, socket) do
    name = String.trim(params["name"] || params["value"] || "")

    cond do
      name == "" ->
        {:noreply, assign(socket, trip_typed: "")}

      name == socket.assigns.trip ->
        {:noreply, assign(socket, trip_typed: name)}

      true ->
        {:noreply,
         socket
         |> assign(trip: name, trip_typed: name)
         |> put_toast("Umbenannt in „#{name}“ (Demo).")}
    end
  end

  def handle_event("import", %{"import" => %{"file" => file}} = params, socket) do
    mode = if params["mode"] == "replace", do: "ersetzt", else: "ergänzt"
    {:noreply, put_flash(socket, :info, "Buchungen aus „#{file}“ #{mode} (Demo).")}
  end

  def handle_event("close_account", params, socket) do
    target = get_in(params, ["close", "target"])
    to = if target in [nil, ""], do: "", else: ", Rest auf „#{target}“"
    {:noreply, put_flash(socket, :info, "Konto geschlossen (Demo)#{to}.")}
  end

  def handle_event("rename", %{"name" => name}, socket),
    do: {:noreply, put_flash(socket, :info, "Umbenannt (Demo) in „#{name}“.")}

  def handle_event("flash", %{"kind" => kind}, socket) do
    {kind, msg} =
      if kind == "error",
        do: {:error, "Speichern fehlgeschlagen. Bitte versuch es noch einmal."},
        else: {:info, "Ausgabe „Wocheneinkauf“ angelegt."}

    {:noreply, put_flash(socket, kind, msg)}
  end

  def handle_event("toast", %{"kind" => "action"}, socket) do
    {:noreply,
     put_toast(socket, "Bananen abgehakt",
       action: "Rückgängig",
       on_action: Phoenix.LiveView.JS.push("toast", value: %{kind: "undone"})
     )}
  end

  def handle_event("toast", %{"kind" => "assigned"}, socket) do
    {:noreply,
     put_toast(socket, "60,00 € „Urlaub“ zugewiesen (Demo).",
       action: "Rückgängig",
       on_action: Phoenix.LiveView.JS.push("toast", value: %{kind: "unassigned"})
     )}
  end

  def handle_event("toast", %{"kind" => "unassigned"}, socket),
    do: {:noreply, put_toast(socket, "Zuweisen rückgängig gemacht (Demo).")}

  def handle_event("toast", %{"kind" => "uncovered"}, socket),
    do: {:noreply, put_toast(socket, "Decken rückgängig gemacht (Demo).")}

  def handle_event("toast", %{"kind" => "undone"}, socket),
    do: {:noreply, put_toast(socket, "Bananen wieder auf der Liste")}

  def handle_event("toast", _params, socket),
    do: {:noreply, put_toast(socket, "Milch hinzugefügt")}

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :pages, @pages)

    ~H"""
    <a
      href="#main"
      class="sr-only focus:not-sr-only focus:fixed focus:top-2 focus:start-2 btn btn-sm z-50"
    >
      Zum Inhalt springen
    </a>
    <header class="border-b border-base-content/10">
      <div class="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8 py-4 flex flex-wrap items-center gap-x-6 gap-y-3">
        <div class="flex items-center gap-3 min-w-0 grow basis-72">
          <img src="/images/setzkasten.webp" alt="" class="size-12 shrink-0" />
          <div class="min-w-0">
            <p class="text-2xl font-semibold">setzkasten</p>
            <p class="text-sm text-base-content/70 max-w-prose">
              Komponentenkatalog · daisyUI 5.5.20 + Tailwind 4.3.3 · Themes <code>zipfel-light</code>
              / <code>zipfel-dark</code>
            </p>
          </div>
        </div>
        <.theme_toggle id="theme-top" />
      </div>
    </header>
    <details
      id="toc-phone"
      class="lg:hidden sticky top-0 z-40 bg-base-100 border-b border-base-content/10"
      phx-mounted={Phoenix.LiveView.JS.ignore_attributes(["open"])}
    >
      <summary class="cursor-pointer px-4 py-3 font-semibold flex items-center gap-2">
        <.icon name="list" />Inhalt: {@page.title()}
      </summary>
      <nav aria-label="Seiten (kompakt)" class="border-t border-base-content/10">
        <ul class="menu w-full">{nav_items(assigns)}</ul>
      </nav>
    </details>
    <div class="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8 py-6 lg:grid lg:grid-cols-[13rem_minmax(0,1fr)] lg:gap-10">
      <nav
        aria-label="Seiten"
        class="hidden lg:block sticky top-4 self-start max-h-[calc(100vh-2rem)] overflow-y-auto"
      >
        <ul class="menu w-full p-0">{nav_items(assigns)}</ul>
      </nav>
      <main id="main" class="min-w-0 pb-12">
        <h1 class="text-2xl font-semibold mb-6">{@page.title()}</h1>
        <div class="space-y-12">{@page.render(assigns)}</div>
      </main>
    </div>
    <.flash_group flash={@flash} />
    <.confirm_dialog />
    """
  end

  defp year_param(year) do
    case Integer.parse(year || "") do
      {year, ""} when year in 2020..2026 -> year
      _ -> 2026
    end
  end

  defp nav_items(assigns) do
    ~H"""
    <li :for={{slug, module} <- @pages}>
      <.link
        navigate={"/" <> slug}
        class={slug == @slug && "menu-active"}
        aria-current={slug == @slug && "page"}
      >
        {module.title()}
      </.link>
    </li>
    <li class="menu-title text-base-content/70">Screens</li>
    <li :for={{slug, title} <- Setzkasten.Dev.ScreenLive.screens()}>
      <.link navigate={"/screens/" <> slug}>{title}</.link>
    </li>
    """
  end
end
