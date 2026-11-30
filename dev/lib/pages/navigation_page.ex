defmodule Setzkasten.Dev.Pages.NavigationPage do
  @moduledoc false
  use Phoenix.Component
  use Setzkasten
  import Setzkasten.Dev.Demo
  alias Phoenix.LiveView.JS

  def title, do: "Navigation"
  def summary, do: "segmented, tabs, breadcrumbs, stepper, dropdown"

  def render(assigns) do
    ~H"""
    <.showcase
      id="segmented"
      name="<.segmented>"
      title="Segment-Auswahl"
      code={code(0)}
    >
      <:intro>
        Eine Wahl aus wenigen Optionen (Zeitraum, Ansicht): <code>join</code>
        aus Buttons, die gewählte
        Option in der neutralen Auswahlfarbe <code>selected</code>. Vier Modi: Links, Buttons, Formularfeld
        mit einer oder mehreren Optionen.
      </:intro>
      <.demo title="mode={:patch}, size={:sm} (klickbar, Zustand in der URL)">
        <.segmented
          id="range"
          mode={:patch}
          size={:sm}
          label="Zeitraum"
          value={@range}
          options={[
            {"1M", "1m", "/navigation?r=1m"},
            {"6M", "6m", "/navigation?r=6m"},
            {"1J", "1y", "/navigation?r=1y"},
            {"5J", "5y", "/navigation?r=5y"},
            {"Max", "max", "/navigation?r=max"}
          ]}
        />
      </.demo>
      <.demo title="Kurze Labels mit long_label (Screenreader: „1 Monat“, „6 Monate“ …)">
        <.segmented
          id="range-long"
          mode={:patch}
          size={:sm}
          label="Zeitraum"
          value={@range}
          options={[
            %{label: "1 M", long_label: "1 Monat", value: "1m", path: "/navigation?r=1m"},
            %{label: "6 M", long_label: "6 Monate", value: "6m", path: "/navigation?r=6m"},
            %{label: "1 J", long_label: "1 Jahr", value: "1y", path: "/navigation?r=1y"},
            %{label: "5 J", long_label: "5 Jahre", value: "5y", path: "/navigation?r=5y"},
            {"Max", "max", "/navigation?r=max"}
          ]}
        />
      </.demo>
      <.demo title="block (volle Breite, gleich breite Optionen; fünf passen auf 360px)">
        <.segmented
          id="range-block"
          mode={:patch}
          size={:sm}
          label="Zeitraum"
          value={@range}
          block
          options={[
            {"1M", "1m", "/navigation?r=1m"},
            {"6M", "6m", "/navigation?r=6m"},
            {"1J", "1y", "/navigation?r=1y"},
            {"5J", "5y", "/navigation?r=5y"},
            {"Max", "max", "/navigation?r=max"}
          ]}
        />
      </.demo>
      <.demo title="block={:phone} im Seitenkopf (unter sm eigene Zeile unter dem Titel)">
        <.header level={2}>
          Performance
          <:actions>
            <.button size={:sm} icon="chevron-down">Gesamt</.button>
            <.segmented
              id="range-phone"
              mode={:patch}
              size={:sm}
              label="Zeitraum"
              value={@range}
              block={:phone}
              options={[
                {"1 M", "1m", "/navigation?r=1m"},
                {"YTD", "ytd", "/navigation?r=ytd"},
                {"1 J", "1y", "/navigation?r=1y"},
                {"Max", "max", "/navigation?r=max"}
              ]}
            />
          </:actions>
        </.header>
      </.demo>
      <.demo title="mode={:button}, size={:md}">
        <.segmented
          id="view"
          mode={:button}
          label="Ansicht"
          value={@view}
          phx-click="view"
          options={[
            %{label: "Liste", value: "list", icon: "list"},
            %{label: "Anteile", value: "shares", icon: "chart-pie"}
          ]}
        />
      </.demo>
      <.demo title="mode={:radio} (Formularfeld, native Radios)">
        <.segmented
          id="split-seg"
          mode={:radio}
          name="split"
          label="Aufteilung"
          value="equal"
          options={[{"Gleich", "equal"}, {"Anteile", "shares"}, {"Beträge", "exact"}]}
        />
      </.demo>
      <.demo title="Als Formularfeld: sichtbares Label, Fehler und Hilfe wie bei input">
        <form class="max-w-md" phx-submit="noop">
          <.segmented
            id="plan-weekdays"
            mode={:checkbox}
            name="plan[weekdays]"
            label="Wochentage"
            value={[]}
            size={:sm}
            errors={["Wähle mindestens einen Tag"]}
            help="Die Erinnerung kommt an diesen Tagen um 7 Uhr."
            options={[
              %{label: "Mo", long_label: "Montag", value: "mon"},
              %{label: "Di", long_label: "Dienstag", value: "tue"},
              %{label: "Mi", long_label: "Mittwoch", value: "wed"},
              %{label: "Do", long_label: "Donnerstag", value: "thu"},
              %{label: "Fr", long_label: "Freitag", value: "fri"},
              %{label: "Sa", long_label: "Samstag", value: "sat"},
              %{label: "So", long_label: "Sonntag", value: "sun"}
            ]}
          />
        </form>
      </.demo>
      <.demo title="mode={:checkbox} (Mehrfachauswahl, gesendet als weekdays[])">
        <.segmented
          id="weekdays-seg"
          mode={:checkbox}
          name="weekdays"
          label="Wochentage"
          value={~w(mon tue wed thu fri)}
          size={:sm}
          options={[
            %{label: "Mo", long_label: "Montag", value: "mon"},
            %{label: "Di", long_label: "Dienstag", value: "tue"},
            %{label: "Mi", long_label: "Mittwoch", value: "wed"},
            %{label: "Do", long_label: "Donnerstag", value: "thu"},
            %{label: "Fr", long_label: "Freitag", value: "fri"},
            %{label: "Sa", long_label: "Samstag", value: "sat"},
            %{label: "So", long_label: "Sonntag", value: "sun"}
          ]}
        />
      </.demo>
    </.showcase>

    <.showcase
      id="tabs"
      name="<.tabs>"
      title="Reiter-Navigation"
      code={code(1)}
    >
      <:intro>
        Wechsel zwischen Geschwister-Ansichten eines Objekts. Nur Links, serverseitig, aktiv per <code>aria-current="page"</code>; scrollt auf dem Handy waagerecht, randlos, mit Ausblendung am Ende, solange mehr folgt. Ein aktiver Reiter außer Sicht wird beim Laden hereingescrollt.
      </:intro>
      <.demo title="Sieben Bereiche (CMS), aktiv: Navigation">
        <.tabs label="Bereiche">
          <:tab patch="/navigation">Posts</:tab>
          <:tab patch="/navigation">Seiten</:tab>
          <:tab patch="/navigation">Bücher</:tab>
          <:tab patch="/navigation">Medien</:tab>
          <:tab patch="/navigation">Links</:tab>
          <:tab patch="/navigation" active>Navigation</:tab>
          <:tab patch="/navigation">Einstellungen</:tab>
        </.tabs>
        <:note>Inaktive Reiter in base-content 70 % (Theme-Patch; daisyUI: 50 %, 3,4:1).</:note>
      </.demo>
    </.showcase>

    <.showcase
      id="breadcrumbs"
      name="<.breadcrumbs>"
      title="Seitenpfad"
      code={code(3)}
    >
      <:intro>
        Für Detailseiten, im <code>:bar</code> des Gerüsts statt der Marke. Eltern als Links, die
        aktuelle Seite als <code>&lt;h1&gt;</code>; auf dem Handy nur „‹ Eltern“.
      </:intro>
      <.demo title="Mit Status">
        <div class="flex min-w-0 items-center gap-3 border-b border-base-content/10 pb-3">
          <.breadcrumbs>
            <:crumb patch="/navigation">Posts</:crumb>
            <:crumb>Was ich aus 100 Code-Reviews gelernt habe (überarbeitet)</:crumb>
          </.breadcrumbs>
          <.badge tone={:info}>Ungespeicherte Änderungen</.badge>
        </div>
      </.demo>
    </.showcase>

    <.showcase id="stepper" name="<.stepper>" title="Zeitraum blättern" code={code(4)}>
      <:intro>
        Ein Zeitraum zwischen Zurück und Weiter: Ghost-Icon-Buttons mit Chevron („Früher“,
        „Später“), der Zeitraum fett in <code>tabular-nums</code>. Die Enden sind Links (<code>patch</code>, <code>navigate</code>, <code>href</code>) oder Buttons (<code>on_click</code>
        mit <code>value</code>); ein gesperrtes Ende ist ein gesperrter Button, kein Link.
      </:intro>
      <.demo title="Jahr als Überschrift, heading={2}, patch (Zustand in der URL)">
        <div class="flex flex-wrap items-center justify-between gap-4">
          <.stepper id="year-stepper" heading={2} label="Jahr" label_class="text-2xl">
            <:prev
              id="year-prev"
              patch={"/navigation?y=#{@year - 1}"}
              disabled={@year == 2020}
              label="Voriges Jahr"
            />
            {@year}
            <:next
              id="year-next"
              patch={"/navigation?y=#{@year + 1}"}
              disabled={@year == 2026}
              label="Nächstes Jahr"
            />
          </.stepper>
          <.button size={:sm} icon="download">Export</.button>
        </div>
      </.demo>
      <.demo title="Jahr in der Werkzeugleiste, size={:sm}">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <.segmented
            id="year-view"
            mode={:button}
            size={:sm}
            label="Ansicht"
            value={@view}
            phx-click="view"
            options={[{"Liste", "list"}, {"Anteile", "shares"}]}
          />
          <.stepper size={:sm} label="Jahr">
            <:prev patch={"/navigation?y=#{@year - 1}"} disabled={@year == 2020} />
            {@year}
            <:next patch={"/navigation?y=#{@year + 1}"} disabled={@year == 2026} />
          </.stepper>
        </div>
      </.demo>
      <.demo title="Monat mit on_click und value, feste Breite (label_class)">
        <.stepper id="month-stepper" label="Monat" label_class="min-w-36 text-center">
          <:prev id="month-prev" on_click="step_month" value={%{months: -1}} disabled={@month == 1} />
          {month_name(@month)} 2026
          <:next id="month-next" on_click="step_month" value={%{months: 1}} disabled={@month == 12} />
        </.stepper>
        <:note>
          Ohne feste Breite rückt der Chevron rechts mit der Länge des Monatsnamens; mit
          <code>min-w-36 text-center</code>
          bleiben beide stehen.
        </:note>
      </.demo>
    </.showcase>

    <.showcase
      id="dropdown"
      name="<.dropdown>"
      title="Aufklappmenü"
      code={code(2)}
    >
      <:intro>
        Konto-Menü, Zeilen-Menü, Website-Wechsler. Natives <code>&lt;details&gt;</code>; schließt
        bei Klick daneben, Escape und nach der Auswahl. Einträge mit <code>plush</code> zeigen ihr
        Plüsch in 24px, ohne Bild ihr <code>icon</code>; mit Plüsch stehen alle Beschriftungen in
        einer Spalte.
      </:intro>
      <.demo
        title="Website-Wechsler (offen) und Konto"
        class="flex h-72 flex-wrap items-start justify-between gap-4"
      >
        <.dropdown id="site-switcher" open>
          <:trigger><.icon name="globe" />Feldnotizen</:trigger>
          <:item patch="/navigation" active>Feldnotizen</:item>
          <:item patch="/navigation">Gartenbuch</:item>
          <:item patch="/navigation">Rezepte</:item>
          <:item patch="/navigation" icon="building-2" divider>Alle Websites</:item>
        </.dropdown>
        <.dropdown id="account" label="Konto" align={:end} variant={:ghost}>
          <:trigger>
            <.avatar initials="JM" size={:sm} />
            <span class="hidden sm:inline">demo@example.com</span>
          </:trigger>
          <:item patch="/navigation" icon="settings">Einstellungen</:item>
          <:item patch="/navigation" icon="key-round">Passkeys</:item>
          <:item patch="/navigation" icon="log-out">Abmelden</:item>
        </.dropdown>
      </.demo>
      <.demo title="Bereichsmenü mit Plüsch (offen)" class="flex h-56 items-start">
        <.dropdown id="area-menu" variant={:ghost} open>
          <:trigger><.plush name="piggy" size={:sm} />Finanzen</:trigger>
          <:item patch="/navigation" plush="piggy" icon="wallet" active>Finanzen</:item>
          <:item patch="/navigation" plush="receipt" icon="receipt">Kasse</:item>
          <:item patch="/navigation" plush="settings" icon="settings" divider>
            Einstellungen
          </:item>
        </.dropdown>
      </.demo>
      <.demo
        title="Monatsmenü: Breite nach Inhalt, deaktiviert mit Grund, gefährlich"
        class="flex h-56 items-start justify-end"
      >
        <.dropdown
          id="month-menu"
          label="Monat"
          align={:end}
          variant={:ghost}
          chevron={false}
          trigger_class="btn-sm btn-square"
        >
          <:trigger><.icon name="ellipsis-vertical" /></:trigger>
          <:item id="month-fill" icon="target" on_click={JS.push("noop")}>
            Unterfinanzierte füllen (177,31 €)
          </:item>
          <:item id="month-fill-empty" icon="target" disabled subtitle="Zu verteilen ist leer">
            Unterfinanzierte füllen
          </:item>
          <:item
            id="month-reset"
            icon="rotate-ccw"
            danger
            divider
            confirm="Alle Zuweisungen im November zurücksetzen?"
            confirm_label="Zurücksetzen"
            on_click={JS.push("noop")}
          >
            Zuweisungen zurücksetzen …
          </:item>
        </.dropdown>
        <:note>
          Am rechten Rand: das Menü hält 16px Abstand zum Fensterrand. Offen hat der Ghost-Auslöser
          eine Füllung, auch im Dunkeln.
        </:note>
      </.demo>
      <.demo title="Buttons mit aktivem Eintrag (Sortierung)" class="flex h-56 items-start">
        <.dropdown id="sort" label="Sortierung" variant={:ghost} chevron>
          <:trigger>Sortiert nach {if @sort == "amount", do: "Betrag", else: "Datum"}</:trigger>
          <:item on_click={JS.push("sort", value: %{by: "date"})} active={@sort == "date"}>
            Datum
          </:item>
          <:item on_click={JS.push("sort", value: %{by: "amount"})} active={@sort == "amount"}>
            Betrag
          </:item>
        </.dropdown>
      </.demo>
    </.showcase>
    """
  end

  defp code(0) do
    ~S"""
    <.segmented mode={:patch} value={@range} label="Zeitraum" size={:sm}
      options={[{"1M", "1m", ~p"/?r=1m"}, {"1J", "1y", ~p"/?r=1y"}, {"Max", "max", ~p"/?r=max"}]} />
    <.segmented mode={:patch} value={@range} label="Zeitraum" size={:sm}
      options={[%{label: "1 M", long_label: "1 Monat", value: "1m", path: ~p"/?r=1m"}, …]} />
    <.segmented mode={:button} value={@view} label="Ansicht" phx-click="view"
      options={[%{label: "Liste", value: "list", icon: "list"}, {"Anteile", "shares"}]} />
    <.segmented mode={:radio} field={@form[:split]} label="Aufteilung" options={…} />
    <.segmented mode={:checkbox} field={@form[:weekdays]} label="Wochentage"
      help="Die Erinnerung kommt an diesen Tagen um 7 Uhr."
      options={[%{label: "Mo", long_label: "Montag", value: "mon"}, …]} />
    <.segmented mode={:patch} value={@range} label="Zeitraum" size={:sm} block options={…} />
    <%!-- in the header's actions: full width under the title on phones only --%>
    <.segmented mode={:patch} value={@range} label="Zeitraum" size={:sm} block={:phone} options={…} />
    """
  end

  defp code(1) do
    ~S"""
    <.tabs label="Bereiche">
      <:tab navigate={~p"/sites/#{@site}/posts"} active>Posts</:tab>
      <:tab navigate={~p"/sites/#{@site}/pages"}>Seiten</:tab>
    </.tabs>
    """
  end

  defp code(3) do
    ~S"""
    <:bar>
      <.breadcrumbs>
        <:crumb navigate={~p"/posts"}>Posts</:crumb>
        <:crumb>{@post.title}</:crumb>
      </.breadcrumbs>
      <.badge tone={:info}>Ungespeicherte Änderungen</.badge>
    </:bar>
    """
  end

  defp code(4) do
    ~S"""
    <.stepper heading={1} label="Jahr" label_class="text-2xl">
      <:prev patch={~p"/dividenden?jahr=#{@year - 1}"} />
      {@year}
      <:next patch={~p"/dividenden?jahr=#{@year + 1}"} disabled={@year == @this_year} />
    </.stepper>

    <.stepper size={:sm} label="Monat" label_class="min-w-36 text-center">
      <:prev on_click="step" value={%{months: -1}} label="Voriger Monat" />
      {month_name(@month)}
      <:next on_click={JS.push("step", value: %{months: 1})} label="Nächster Monat" />
    </.stepper>
    """
  end

  defp code(2) do
    ~S"""
    <.dropdown id="account" label="Konto" align={:end} variant={:ghost}>
      <:trigger><.avatar initials="JM" size={:sm} /> jonas@…</:trigger>
      <:item navigate={~p"/users/settings"} icon="settings">Einstellungen</:item>
      <:item href={~p"/users/log-out"} method="delete" icon="log-out">Abmelden</:item>
    </.dropdown>
    <.dropdown id="area-menu" variant={:ghost}>
      <:trigger><.plush name="piggy" size={:sm} />Finanzen</:trigger>
      <:item navigate={~p"/budget"} plush="piggy" icon="wallet" active>Finanzen</:item>
      <:item navigate={~p"/kasse"} plush="receipt" icon="receipt">Kasse</:item>
    </.dropdown>
    <.dropdown id="month" label="Monat" align={:end} variant={:ghost} chevron={false}
               trigger_class="btn-sm btn-square">
      <:trigger><.icon name="ellipsis-vertical" /></:trigger>
      <:item icon="target" disabled={@free == 0} subtitle={@free == 0 && "Zu verteilen ist leer"}
             on_click={JS.push("fill")}>Unterfinanzierte füllen</:item>
      <:item icon="rotate-ccw" danger divider confirm="Alle Zuweisungen zurücksetzen?"
             confirm_label="Zurücksetzen" on_click={JS.push("reset")}>Zuweisungen zurücksetzen …</:item>
    </.dropdown>
    """
  end

  @months ~w(Januar Februar März April Mai Juni Juli August September Oktober November Dezember)
  defp month_name(month), do: Enum.at(@months, month - 1)
end
