defmodule Setzkasten.DataTest do
  use Setzkasten.ComponentCase, async: true

  @rows [%{id: 1, name: "SAP", value: 120_905}, %{id: 2, name: "Gold", value: -500}]

  test "table is flat, tabular and aligns numeric columns" do
    assigns = %{rows: @rows}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows} row_id={&"row-#{&1.id}"}>
        <:col :let={r} label="Name">{r.name}</:col>
        <:col :let={r} label="Wert" align={:end} show_from={:md}><.amount value={r.value} /></:col>
      </.table>
      """)

    assert classes(doc, "div") |> Enum.take(4) ==
             ~w(overflow-x-auto border-y border-base-content/10 max-sm:-mx-4)

    assert classes(doc, "table") == ~w(table tabular-nums)
    assert attr(doc, "th:first-child", "scope") == "col"

    assert classes(doc, "th:last-child") ==
             ~w(text-end tabular-nums whitespace-nowrap hidden md:table-cell)

    assert count(doc, "tbody#t tr[id^=row-]") == 2
  end

  test "flush, size and zebra" do
    assigns = %{rows: @rows}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows} flush size={:sm} zebra>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)

    assert classes(doc, "div") == ["overflow-x-auto"]
    # :sm keeps 14px text and the side padding of :md; only the rows get tighter.
    assert classes(doc, "table") == [
             "table",
             "tabular-nums",
             "[&_:is(th,td)]:py-2",
             "table-zebra"
           ]
  end

  test "dense tables: 36px rows on fine pointers, 44px on coarse, 32px controls in cells" do
    assigns = %{rows: @rows}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows} size={:dense}>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)

    assert classes(doc, "table") == ~w(table tabular-nums setzkasten-table-dense)

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert css =~
             ~r/\.setzkasten-table-dense :where\(th, td\) \{\s*height: 2.25rem;\s*padding-block: 0;/

    assert css =~
             ~r/\.setzkasten-table-dense :where\(th, td\) :is\(\.input, \.select, \.btn\) \{\s*--size: calc\(var\(--size-field, 0.25rem\) \* 8\);/

    assert css =~
             ~r/@media \(pointer: coarse\) \{\s*\.setzkasten-table-dense :where\(th, td\) \{\s*height: 2.75rem;/
  end

  test "a selected or current row takes the row-selected fill and a selected bar at its start" do
    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))
    assert length(String.split(css, "--color-row-selected: oklch(")) == 5

    assert css =~
             ~r/\.table tbody tr:is\(\[aria-selected="true"\], \[aria-current\]:not\(\[aria-current="false"\]\)\) \{\s*background-color: var\(--color-row-selected\);\s*& > :first-child \{\s*box-shadow: inset 3px 0 0 var\(--color-selected\);/
  end

  test "row link stretches over the row" do
    assigns = %{rows: @rows}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows} row_link={&"/w/#{&1.id}"}>
        <:col :let={r} label="Name">{r.name}</:col>
        <:col :let={r} label="Wert">{r.value}</:col>
      </.table>
      """)

    assert classes(doc, "tbody tr") ==
             ~w(relative row-hover has-[td:first-child>a:active]:bg-base-200)

    assert attr(doc, "tbody tr:first-child td:first-child a", "href") == "/w/1"
    link = classes(doc, "tbody tr:first-child td:first-child a")

    assert Enum.all?(
             ~w(after:absolute after:inset-0 focus-visible:outline-none focus-visible:after:outline-2
                focus-visible:after:-outline-offset-2 focus-visible:after:outline-primary),
             &(&1 in link)
           )

    assert count(doc, "td:last-child a") == 0
  end

  test "a row whose link is nil has no link and no hover" do
    assigns = %{rows: @rows}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows} row_id={&"row-#{&1.id}"} row_link={&(&1.id == 1 && "/w/1")}>
        <:col :let={r} label="Name">{r.name}</:col>
      </.table>
      """)

    assert classes(doc, "#row-1") ==
             ~w(relative row-hover has-[td:first-child>a:active]:bg-base-200)

    assert classes(doc, "#row-2") == []
    assert count(doc, "#row-2 a") == 0
    assert text(doc, "#row-2 td") == "Gold"
    refute LazyHTML.to_html(doc) =~ ~s(href="#")
  end

  test "row attrs land on the tr and merge their class" do
    attrs = fn r ->
      if r.id == 1,
        do: %{"aria-current": "true", class: "font-semibold", "data-kind": "stock"},
        else: [hidden: true]
    end

    assigns = %{rows: @rows, attrs: attrs, groups: [%{id: "a", label: "A", rows: @rows}]}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows} row_id={&"row-#{&1.id}"} row_link={&"/w/#{&1.id}"} row_attrs={@attrs}>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)

    assert classes(doc, "#row-1") ==
             ~w(relative row-hover has-[td:first-child>a:active]:bg-base-200 font-semibold)

    assert attr(doc, "#row-1", "aria-current") == "true"
    assert attr(doc, "#row-1", "data-kind") == "stock"
    assert attr(doc, "#row-2", "hidden") != nil

    doc =
      parse(~H"""
      <.table id="g" groups={@groups} row_attrs={@attrs}>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)

    assert count(doc, "tbody#g-a tr[aria-current=true]") == 1

    stream = Phoenix.LiveView.LiveStream.new(:items, 0, @rows, [])
    assigns = %{stream: stream, attrs: attrs}

    doc =
      parse(~H"""
      <.table id="s" rows={@stream} row_attrs={@attrs}>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)

    assert attr(doc, "tr[id^=items-][aria-current]", "data-kind") == "stock"
  end

  test "row_attrs may return nil, a string class, and never replaces the row id" do
    attrs = fn
      %{id: 1} -> %{"class" => "font-semibold", "id" => "other", "data-kind" => "stock"}
      _ -> nil
    end

    assigns = %{rows: @rows, attrs: attrs}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows} row_id={&"row-#{&1.id}"} row_attrs={@attrs}>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)

    assert classes(doc, "#row-1") == ~w(font-semibold)
    assert attr(doc, "#row-1", "data-kind") == "stock"
    assert count(doc, "#other") == 0
    assert count(doc, "#row-2") == 1
    assert attr(doc, "#row-2", "class") in [nil, ""]

    doc =
      parse(~H"""
      <.table id="k" rows={@rows} row_id={&"k-#{&1.id}"} row_attrs={&[id: "x-#{&1.id}"]}>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)

    assert count(doc, "#k-1") == 1
    assert count(doc, "#x-1") == 0
  end

  test "groups become tbodies with colgroup rows; foot and empty rows" do
    assigns = %{groups: [%{id: "a", label: "Depot A", rows: @rows}]}

    doc =
      parse(~H"""
      <.table id="t" groups={@groups}>
        <:col :let={r} label="Name">{r.name}</:col>
        <:col :let={r} label="Wert">{r.value}</:col>
        <:foot>
          <th scope="row">Gesamt</th><td>1</td>
        </:foot>
      </.table>
      """)

    assert attr(doc, "tbody#t-a th", "scope") == "colgroup"
    assert attr(doc, "tbody#t-a th", "colspan") == "2"
    assert text(doc, "tfoot tr.font-semibold th") == "Gesamt"

    doc =
      parse(~H"""
      <.table id="e" rows={[]}>
        <:col :let={r}>{r}</:col><:empty>Leer</:empty>
      </.table>
      """)

    assert "only:table-row" in classes(doc, "#e-empty")
  end

  test "table row actions: icon buttons in a last column, attrs per row" do
    assigns = %{groups: [%{id: "a", label: "A", rows: @rows}]}

    doc =
      parse(~H"""
      <.table id="t" groups={@groups} actions_show_from={:md}>
        <:col :let={r} label="Name">{r.name}</:col>
        <:action
          label={&"Bearbeiten: #{&1.name}"}
          icon="pencil"
          id={&"edit-#{&1.id}"}
          patch={&if(&1.value > 0, do: "/s/#{&1.id}/edit")}
        />
        <:action
          label="Löschen"
          icon="trash-2"
          on_click="delete"
          confirm={&"„#{&1.name}“ löschen?"}
        />
        <:foot>
          <th>Summe</th>
        </:foot>
      </.table>
      """)

    assert classes(doc, "thead th:last-child") == ~w(w-0 hidden md:table-cell)
    assert text(doc, "thead th:last-child .sr-only") == "Aktionen"
    assert attr(doc, "#t-a th[scope=colgroup]", "colspan") == "2"
    assert classes(doc, "tfoot td") == ~w(hidden md:table-cell)

    cell = "tbody tr:nth-child(2) td.setzkasten-row-actions"
    assert classes(doc, cell) == ~w(setzkasten-row-actions w-0 py-0! hidden md:table-cell)
    assert attr(doc, "#{cell} a#edit-1", "aria-label") == "Bearbeiten: SAP"
    assert attr(doc, "#{cell} a#edit-1", "href") == "/s/1/edit"
    assert attr(doc, "#{cell} button", "aria-haspopup") == "dialog"
    assert [%{"event" => "delete"}] = pushes(attr(doc, "#{cell} button", "phx-click"))
    assert doc |> attr("#{cell} button", "phx-click") |> String.contains?("„SAP“ löschen?")

    # Gold's patch is nil: that row has no edit button, only the delete one.
    assert count(doc, "#edit-2") == 0
    assert count(doc, "tbody tr:nth-child(3) td.setzkasten-row-actions button") == 1

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))
    assert css =~ "@media (hover: hover) and (pointer: fine) {\n    .setzkasten-row-actions > * {"

    assert css =~
             ~r/tr:is\(:hover, :focus-within, .*\) > \.setzkasten-row-actions > \* \{\s*opacity: 1;/
  end

  test "a group without a label has no head row; a folding one needs a label" do
    assigns = %{
      groups: [
        %{id: "main", label: nil, rows: @rows},
        %{id: "old", label: "Ausgemustert", rows: @rows, fold: :closed}
      ]
    }

    doc =
      parse(~H"""
      <.table id="t" groups={@groups}>
        <:col :let={r} label="Name">{r.name}</:col>
      </.table>
      """)

    assert count(doc, "#t-main th") == 0
    assert count(doc, "#t-main tr") == 2
    assert count(doc, "#t-old th button") == 1

    assigns = %{groups: [%{id: "x", label: nil, rows: @rows, fold: :closed}]}

    assert_raise ArgumentError, ~r/needs a label/, fn ->
      parse(~H"""
      <.table id="t" groups={@groups}>
        <:col :let={r}>{r.name}</:col>
      </.table>
      """)
    end
  end

  test "a column's label can be for screen readers only" do
    assigns = %{rows: @rows}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows}>
        <:col :let={r} label="Name">{r.name}</:col>
        <:col :let={r} label="Hinweise" hide_label>{r.name}</:col>
      </.table>
      """)

    assert text(doc, "thead th:first-child") == "Name"
    assert count(doc, "thead th:first-child .sr-only") == 0
    assert text(doc, "thead th:last-child .sr-only") == "Hinweise"
  end

  test "a folding group's head is a button that toggles its rows in the browser" do
    assigns = %{
      groups: [
        %{id: "a", label: "Aktiv", rows: @rows},
        %{id: "b", label: "Ausgemustert", rows: @rows, fold: :closed},
        %{id: "c", label: "Offen", rows: @rows, fold: :open}
      ]
    }

    doc =
      parse(~H"""
      <.table id="t" groups={@groups}>
        <:col :let={r} label="Name">{r.name}</:col>
      </.table>
      """)

    assert count(doc, "#t-a button") == 0
    assert text(doc, "#t-a th") == "Aktiv"

    assert attr(doc, "#t-b", "data-folded") == ""
    assert attr(doc, "#t-b th button", "aria-expanded") == "false"
    assert attr(doc, "#t-b th button", "aria-controls") == "t-b"
    assert text(doc, "#t-b th button span") == "2"
    assert count(doc, "#t-b th button svg") == 1

    assert attr(doc, "#t-c", "data-folded") == nil
    assert attr(doc, "#t-c th button", "aria-expanded") == "true"

    ops = doc |> attr("#t-b button", "phx-click") |> Jason.decode!()

    assert ops == [
             ["toggle_attr", %{"attr" => ["data-folded", ""], "to" => %{"closest" => "tbody"}}],
             ["toggle_attr", %{"attr" => ["aria-expanded", "true", "false"]}]
           ]

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))
    assert css =~ ~r/tbody\[data-folded\] > tr:not\(:first-child\) \{\s*visibility: collapse;/

    hook = colocated_js("Setzkasten.Components.Data")
    assert hook =~ ~s|getComputedStyle(m.el).visibility !== "collapse"|
  end

  test "table supports streams" do
    stream = Phoenix.LiveView.LiveStream.new(:items, 0, @rows, [])
    assigns = %{stream: stream}

    doc = parse(~H|<.table id="s" rows={@stream}>
  <:col :let={r}>{r.name}</:col>
</.table>|)
    assert attr(doc, "tbody", "phx-update") == "stream"
    assert count(doc, "tbody tr[id^=items-]") == 2
  end

  test "cell_sub hides and shows by breakpoint" do
    assigns = %{}
    doc = parse(~H|<.cell_sub hide_from={:lg}>x</.cell_sub>|)
    assert "lg:hidden" in classes(doc, "div")
    doc = parse(~H|<.cell_sub show_from={:lg}>x</.cell_sub>|)
    assert Enum.all?(~w(hidden lg:block), &(&1 in classes(doc, "div")))
  end

  test "show_from and hide_from accept 2xl" do
    assigns = %{rows: @rows}

    doc =
      parse(~H"""
      <.table id="t" rows={@rows}>
        <:col :let={r} label="Name">{r.name}</:col>
        <:col :let={r} label="Wert" show_from={:"2xl"}>{r.value}</:col>
      </.table>
      """)

    assert Enum.all?(~w(hidden 2xl:table-cell), &(&1 in classes(doc, "th:last-child")))
    assert show_from(:"2xl") == "hidden 2xl:table-cell"
    assert "2xl:hidden" in classes(parse(~H|<.cell_sub hide_from={:"2xl"}>x</.cell_sub>|), "div")

    assert Enum.all?(
             ~w(hidden 2xl:block),
             &(&1 in classes(parse(~H|<.cell_sub show_from={:"2xl"}>x</.cell_sub>|), "div"))
           )
  end

  test "list row with link, hover, meta and folded actions" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list>
        <.list_row title="Herbst" navigate="/p/1">
          <:meta>Meta</:meta>
          <:action label="Bearbeiten" icon="pencil" navigate="/p/1/edit" />
          <:action label="Löschen" icon="trash-2" danger confirm="Löschen?" on_click="delete" />
        </.list_row>
      </.list>
      """)

    assert "border-y" in classes(doc, "ul.list")
    assert "after:inset-0" in classes(doc, ".list-col-grow a")
    assert text(doc, ".list-col-grow a") == "Herbst"
    assert count(doc, "div.hidden.md\\:flex .btn-square") == 2
    assert attr(doc, "div.md\\:flex a", "aria-label") == "Bearbeiten: Herbst"
    assert attr(doc, "div.md\\:flex button", "aria-haspopup") == "dialog"
    assert attr(doc, "details summary", "aria-label") == "Aktionen: Herbst"
    assert "text-error-ink" in classes(doc, "details li:last-child button")
    assert attr(doc, "details", "phx-click-away") =~ "remove_attr"
    # No chevron: the hover fill and the title say the row opens.
    assert count(doc, "li > svg.lucide") == 0
    assert "md:hover:bg-base-200" in classes(doc, "li.list-row")
    assert "has-[.list-col-grow>:is(a,button):active]:bg-base-200" in classes(doc, "li.list-row")
    # An open menu lies above the menus of the rows below it.
    assert "open:z-20" in classes(doc, "details")
  end

  test "list row with menu={:always} folds the actions on every width" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Herbst" menu={:always}>
        <:action label="Löschen" icon="trash-2" danger on_click="delete" />
      </.list_row>
      """)

    assert count(doc, "div.md\\:flex") == 0
    refute "md:hidden" in classes(doc, "details")
  end

  test "list row with menu={:always} keeps inline actions as buttons from md" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Herbst" menu={:always}>
        <:action label="Nach oben" icon="chevron-left" on_click="up" inline />
        <:action label="Löschen" icon="trash-2" danger on_click="delete" />
      </.list_row>
      """)

    assert count(doc, "div.md\\:flex button") == 1
    assert attr(doc, "div.md\\:flex button", "aria-label") == "Nach oben: Herbst"
    # In the menu the inline action is only there for phones.
    assert "md:hidden" in classes(doc, "details li:first-child")
    refute "md:hidden" in classes(doc, "details li:last-child")
  end

  test "list row puts trailing content at the end of the meta line on phones" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="T" navigate="/p/1" trailing_on_phone={:meta}>
        <:meta>07.10.2026</:meta>
        <:trailing :let={place} class="md:w-40 md:justify-start">
          <.badge id={"status-#{place}"}>Entwurf</.badge>
        </:trailing>
      </.list_row>
      """)

    refute "max-md:gap-y-1" in classes(doc, "li")
    assert "md:hidden" in classes(doc, ".list-col-grow div:has(> #status-meta)")
    column = classes(doc, "li > div:has(> #status-column)")
    assert Enum.all?(~w(max-md:hidden md:w-40 md:justify-start), &(&1 in column))
    refute "max-md:row-start-2" in column
  end

  test "list row meta lines: one per meta, trailing at the end of the last on phones" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Einkauf">
        <:meta>Bezahlt von Anna für alle</:meta>
        <:meta>Dein Saldo: 3,00 €</:meta>
      </.list_row>
      """)

    lines =
      for line <- find(doc, ".list-col-grow > p.truncate"), do: String.trim(LazyHTML.text(line))

    assert lines ==
             ["Bezahlt von Anna für alle", "Dein Saldo: 3,00 €"]

    doc =
      parse(~H"""
      <.list_row title="Einkauf" trailing_on_phone={:meta}>
        <:meta>Bezahlt von Anna</:meta>
        <:meta>Dein Saldo</:meta>
        <:trailing :let={place}><span id={"badge-#{place}"}>Neu</span></:trailing>
      </.list_row>
      """)

    assert text(doc, ".list-col-grow > p.truncate") == "Bezahlt von Anna"
    assert text(doc, ".list-col-grow > div:has(#badge-meta) > p") == "Dein Saldo"
  end

  test "list row moves trailing content under the title on phones" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list>
        <.list_row title="Ein ziemlich langer Titel" navigate="/p/1">
          <:leading><.icon name="info" /></:leading>
          <:meta>07.10.2026</:meta>
          <:trailing>
            <.badge tone={:success}>Veröffentlicht</.badge>
          </:trailing>
          <:action label="Löschen" icon="trash-2" on_click="delete" />
        </.list_row>
      </.list>
      """)

    assert "max-md:gap-y-1" in classes(doc, "li.list-row")
    trailing = classes(doc, "li.list-row > div:has(> .badge)")
    assert Enum.all?(~w(max-md:row-start-2 max-md:col-start-2 md:justify-end), &(&1 in trailing))
    assert "max-md:row-[1/span_2]" in classes(doc, "li.list-row > div:first-child")
    # The media stays with the first line when the trailing content wraps below.
    assert "max-md:self-start" in classes(doc, "li.list-row > div:first-child")
    assert "max-md:row-[1/span_2]" in classes(doc, "li.list-row > details")

    without_leading =
      parse(~H"""
      <.list_row title="T">
        <:trailing>
          <.badge>Entwurf</.badge>
        </:trailing>
      </.list_row>
      """)

    assert "max-md:col-start-1" in classes(without_leading, "li > div:has(> .badge)")

    plain = parse(~H|<.list_row title="T">
  <:meta>M</:meta>
</.list_row>|)
    refute "max-md:gap-y-1" in classes(plain, "li")
  end

  test "list row action ids and disabled actions" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row id="page-1" title="Über mich">
        <:action id="move-up-1" label="Nach oben" icon="chevron-left" on_click="up" disabled />
        <:action id="delete-1" label="Löschen" icon="trash-2" on_click="delete" />
      </.list_row>
      """)

    assert attr(doc, "#move-up-1", "disabled") != nil
    assert attr(doc, "#delete-1", "disabled") == nil
    assert "menu-disabled" in classes(doc, "details li:has(#move-up-1-menu-item)")
    assert attr(doc, "#move-up-1-menu-item", "disabled") != nil
    assert count(doc, "#delete-1-menu-item") == 1
    assert attr(doc, "details summary", "id") == "page-1-menu-toggle"
  end

  test "list row actions push an event name to their phx-target" do
    assigns = %{myself: %Phoenix.LiveComponent.CID{cid: 3}}

    doc =
      parse(~H"""
      <.list>
        <.list_row title="Herbst">
          <:action
            label="Löschen"
            icon="trash-2"
            id="drop"
            confirm="Löschen?"
            on_click="delete"
            phx-target={@myself}
          />
        </.list_row>
      </.list>
      """)

    for selector <- ["#drop", "#drop-menu-item"] do
      assert [%{"event" => "delete", "target" => 3}] = pushes(attr(doc, selector, "phx-click"))
    end
  end

  test "list row action confirm with its own label" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Entwurf">
        <:action
          label="Verwerfen"
          icon="x"
          confirm="Verwerfen?"
          confirm_label="Verwerfen"
          on_click="discard"
        />
      </.list_row>
      """)

    click = attr(doc, "div.md\\:flex button", "phx-click")
    assert click =~ "#confirm-delete-confirm-label"
    assert click =~ "Verwerfen"
  end

  test "list heading" do
    assigns = %{}
    assert text(parse(~H|<.list_heading>Heute</.list_heading>|), "li.text-xs") == "Heute"
  end

  test "amount formats, tones and exposes a machine value" do
    assigns = %{}
    doc = parse(~H|<.amount value={-7420} tone />|)
    assert attr(doc, "data", "value") == "-74.20"
    assert text(doc, "data") == "−74,20 €"
    assert "text-error-ink" in classes(doc, "data")
    assert "text-success-ink" in classes(parse(~H|<.amount value={1} tone />|), "data")
    assert "text-lg" in classes(parse(~H|<.amount value={1} size={:lg} />|), "data")
  end

  test "amount with whole currency units keeps the exact machine value" do
    assigns = %{}
    doc = parse(~H|<.amount value={-123_456} decimals={0} tone />|)
    assert text(doc, "data") == "−1.235\u00A0€"
    assert attr(doc, "data", "value") == "-1234.56"
    assert "text-error-ink" in classes(doc, "data")

    doc = parse(~H|<.amount value={-40} decimals={0} signed tone />|)
    assert text(doc, "data") == "0\u00A0€"
    assert "text-base-content/70" in classes(doc, "data")
  end

  test "amount pads with invisible figures after its unit to line up on the comma" do
    assigns = %{}

    doc =
      parse(~H|<.amount value={341_250} minor_digits={4} decimals={2..4} pad_decimals={4} />|)

    assert text(doc, "data") == "34,125\u00A0€0"
    assert doc |> find("data") |> LazyHTML.to_html() =~ "34,125\u00A0€<span"
    assert attr(doc, "data", "value") == "34.1250"
    assert text(doc, "data span") == "0"
    assert classes(doc, "data span") == ~w(invisible select-none)
    assert attr(doc, "data span", "aria-hidden") == "true"

    doc = parse(~H|<.amount value={1200} decimals={0} pad_decimals={2} />|)
    assert text(doc, "data span") == ",00"

    doc =
      parse(~H|<.amount value={7_812_345} minor_digits={4} decimals={2..4} pad_decimals={4} />|)

    assert count(doc, "data span") == 0
    assert text(doc, "data") == "781,2345 €"
  end

  test "amount placeholder keeps the slot of the comma, places and unit" do
    assigns = %{}

    doc =
      parse(
        ~H|<.amount value={nil} placeholder="–" minor_digits={4} decimals={2..4} pad_decimals={4} />|
      )

    assert count(doc, "data") == 0
    assert text(doc, "span.tabular-nums") == "–,0000\u00A0€"
    assert text(doc, "span.invisible") == ",0000\u00A0€"
    assert attr(doc, "span.invisible", "aria-hidden") == "true"

    doc =
      parse(
        ~H|<.amount value={nil} placeholder="–" decimals={0} currency="USD" currency_display={:code} />|
      )

    assert doc |> find("span.invisible") |> LazyHTML.to_html() =~ ">\u00A0USD<"
  end

  test "amount in minor units of a currency without cents" do
    assigns = %{}

    doc =
      parse(
        ~H|<.amount value={-4850} currency="JPY" minor_digits={0} currency_display={:code} tone />|
      )

    assert text(doc, "data") == "−4.850\u00A0JPY"
    assert attr(doc, "data", "value") == "-4850"
    assert "text-error-ink" in classes(doc, "data")
  end

  test "stat tile with unit, tone, stale and loading" do
    assigns = %{}
    doc = parse(~H|<.stat label="Saldo" value="−42" unit="€" tone={:error} size={:sm} stale />|)
    assert text(doc, ".stat-title") == "Saldo"

    assert Enum.all?(
             ~w(stat-value tabular-nums text-2xl text-error-ink),
             &(&1 in classes(doc, ".stat-value"))
           )

    assert text(doc, ".stat-desc .badge") == "veraltet"
    assert count(parse(~H|<.stat label="x" loading />|), ".skeleton") == 1
  end

  test "a stat with a target is a link over the whole tile" do
    assigns = %{}
    doc = parse(~H|<.stat label="Dein Saldo" value="12,50" unit="€" navigate="/salden" />|)

    assert text(doc, ".stat-title a[href='/salden']") == "Dein Saldo"
    assert "after:inset-0" in classes(doc, ".stat-title a")
    tile = classes(doc, ".stat")

    assert Enum.all?(
             ~w(relative hover:bg-base-200 has-[a:focus-visible]:outline-2),
             &(&1 in tile)
           )

    plain = parse(~H|<.stat label="Saldo" value="1" />|)
    assert count(plain, ".stat a") == 0
    refute "relative" in classes(plain, ".stat")
  end

  test "a linked stat's link lies above a positioned meter and figure" do
    assigns = %{}

    doc =
      parse(~H"""
      <.stat label="Akku" value="82" unit="%" navigate="/akku">
        <:meter><.bar label="Ladestand" value={82} hide_label /></:meter>
        <:figure><.plush name="sunny" /></:figure>
      </.stat>
      """)

    assert "after:z-1" in classes(doc, ".stat-title a")
    assert count(doc, ".stat-desc .relative") >= 1
  end

  test "stat tones colour the value with the inks, warning included" do
    for {tone, ink} <- [
          success: "text-success-ink",
          warning: "text-warning-ink",
          error: "text-error-ink"
        ] do
      assigns = %{tone: tone}
      assert ink in classes(parse(~H|<.stat label="x" value="1" tone={@tone} />|), ".stat-value")
    end
  end

  test "stats in a stat grid share its rows, so a wrapped label keeps the values level" do
    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert css =~
             ~r/@supports \(grid-template-rows: subgrid\) \{\s*\.setzkasten-stat-grid > \.stat \{\s*grid-row: span 2;\s*grid-template-rows: subgrid;\s*row-gap: 0;/

    assert css =~
             ~r/\.setzkasten-stat-grid:has\(> \.stat > \.stat-desc\) > \.stat \{\s*grid-row: span 3;/

    refute css =~ ~r/\.grid[^{]*> \.stat \{/
  end

  test "a large stat is the hero of a strip: 32px on phones, 40px from sm" do
    assigns = %{}

    value =
      classes(parse(~H|<.stat label="Netto" value="1.234" unit="€" size={:lg} />|), ".stat-value")

    assert Enum.all?(~w(text-[2rem] sm:text-[2.5rem]), &(&1 in value))
    refute "text-2xl" in value
  end

  test "a stat strip lays stats out flat between hairlines, one row from md, two columns below" do
    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    [_, strip] =
      Regex.run(~r/\n@layer utilities \{\n  \.setzkasten-stat-strip \{(.*?)\n\}\n/s, css)

    # In the utilities layer itself, above the tile's border, rounding and fill utilities.
    assert strip =~
             ~r/grid-template-columns: repeat\(2, minmax\(0, 1fr\)\);\s*border-block: var\(--setzkasten-stat-strip-rule\);/

    assert strip =~
             ~r/\.setzkasten-stat-strip > \.stat \{\s*border: 0;\s*border-radius: 0;\s*background-color: transparent;/

    assert strip =~ ~r/\.stat-value \{\s*align-self: last baseline;/

    assert strip =~
             ~r/\.setzkasten-stat-strip > \.stat \{\s*grid-row: span 2;\s*grid-template-rows: subgrid;/

    assert strip =~ ~r/:has\(> \.stat > \.stat-desc\) > \.stat \{\s*grid-row: span 3;/

    [_, phone] = Regex.run(~r/@media \(width < 48rem\) \{(.*?)\n  \}\n/s, strip)
    assert phone =~ ~r/:nth-child\(odd\) \{\s*padding-inline-start: 0;/
    assert phone =~ ~r/:nth-child\(even\) \{\s*padding-inline-end: 0;\s*border-inline-start: var/

    assert phone =~
             ~r/\.stat:not\(:last-child, :nth-last-child\(2\):nth-child\(odd\)\) \{\s*border-block-end: var/

    [_, wide] = Regex.run(~r/@media \(width >= 48rem\) \{(.*?)\n  \}$/s, strip)
    assert wide =~ ~r/grid-auto-flow: column;\s*grid-auto-columns: minmax\(0, 1fr\);/
    assert wide =~ ~r/:first-child \{\s*padding-inline-start: 0;/
    assert wide =~ ~r/:last-child \{\s*padding-inline-end: 0;/
    assert wide =~ ~r/:not\(:first-child\) \{\s*border-inline-start: var/
  end

  test "a stat strip keeps a linked stat's fill and ring, and the stats' notes, meters and animation" do
    assigns = %{}

    doc =
      parse(~H"""
      <div class="setzkasten-stat-strip">
        <.stat id="net" label="Netto" value="1.234" unit="€" size={:lg}>
          <:note>14 Zahlungen</:note>
        </.stat>
        <.stat label="Freibetrag" value="62" unit="%" size={:sm} navigate="/f">
          <:meter><.bar label="Freibetrag" value={62} hide_label /></:meter>
        </.stat>
      </div>
      """)

    assert attr(doc, "#net-value", "phx-hook") == "Setzkasten.Components.Data.LiveValue"
    assert text(doc, "#net .stat-desc") == "14 Zahlungen"
    assert count(doc, ".stat:nth-child(2) .stat-desc progress") == 1

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert css =~
             ~r/\.setzkasten-stat-strip > \.stat\.stat:has\(> \.stat-title > a\):hover \{\s*background-color: var\(--color-base-200\);/

    assert css =~
             ~r/\.setzkasten-stat-strip > \.stat\.stat:has\(a:focus-visible\) \{\s*outline-offset: -2px;/
  end

  test "a stat stretched by its grid row keeps label, value and note at the top" do
    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))
    assert css =~ ~r/  \.stat \{\s*align-content: start;/
  end

  test "a stat figure sits at the end, moves to the label row on phones, hidden unless labelled" do
    assigns = %{}

    doc =
      parse(~H"""
      <.stat id="pv" label="PV" value="486" unit="W" desc="Sonnig" size={:sm}>
        <:figure><img src="/sun.webp" alt="" /></:figure>
      </.stat>
      """)

    figure = classes(doc, ".stat > .stat-figure")
    # w-max: an image's max-width: 100% would let the grid squeeze the figure column.
    assert Enum.all?(~w(stat-figure w-max max-sm:[grid-row:1] max-sm:self-start), &(&1 in figure))
    assert attr(doc, ".stat-figure", "aria-hidden") == "true"
    assert "max-sm:col-span-2" in classes(doc, ".stat-value")
    assert "max-sm:col-span-2" in classes(doc, ".stat-desc")
    # Outside the value, so the rolling number never counts the figure's text.
    assert count(doc, "#pv-value .stat-figure") == 0

    doc =
      parse(~H"""
      <.stat label="CO₂" value="640" unit="ppm">
        <:figure label="Luft gut"><svg></svg></:figure>
      </.stat>
      """)

    assert attr(doc, ".stat-figure", "role") == "img"
    assert attr(doc, ".stat-figure", "aria-label") == "Luft gut"
    assert attr(doc, ".stat-figure", "aria-hidden") == nil

    doc = parse(~H|<.stat label="x" loading>
  <:figure>F</:figure>
</.stat>|)
    assert "max-sm:col-span-2" in classes(doc, ".skeleton")
    assert text(doc, ".stat-figure") == "F"
    refute "max-sm:col-span-2" in classes(parse(~H|<.stat label="x" value="1" />|), ".stat-value")
  end

  test "a stat's meter is a full-width block under the value, its note below" do
    assigns = %{}

    doc =
      parse(~H"""
      <.stat label="Ladestand" value="78" unit="%" desc="entlädt">
        <:meter><.bar label="Ladestand" value={78} hide_label /></:meter>
      </.stat>
      """)

    assert Enum.all?(~w(stat-desc flex flex-col), &(&1 in classes(doc, ".stat-desc")))
    assert count(doc, ".stat-desc > div:first-child progress") == 1
    assert text(doc, ".stat-desc > div:last-child") == "entlädt"
    # One row under the value, so a grid of stats keeps three shared rows.
    assert count(doc, ".stat > .stat-desc") == 1

    plain = parse(~H|<.stat label="x" value="1" desc="Akku" />|)

    assert classes(plain, ".stat-desc") ==
             ~w(stat-desc whitespace-normal flex flex-wrap items-center gap-1)
  end

  test "a bar can drop its visible label and keep it as its name" do
    assigns = %{}
    doc = parse(~H|<.bar label="Ladestand" value={78} hide_label />|)
    assert count(doc, "div > div.text-sm") == 0
    assert attr(doc, "progress", "aria-label") == "Ladestand"

    doc = parse(~H|<.bar label="Ladestand" value={78} hide_label show_value />|)
    assert text(doc, "div > div.text-sm") == "78\u00A0%"
    refute text(doc, "div > div.text-sm") =~ "Ladestand"
  end

  test "stat note slot takes the place of desc" do
    assigns = %{}

    doc =
      parse(~H"""
      <.stat label="Depot" value="63.279" desc="ignoriert">
        <:note><.amount value={50_000} signed tone /> heute</:note>
      </.stat>
      """)

    assert text(doc, ".stat-desc") =~ "heute"
    refute text(doc, ".stat-desc") =~ "ignoriert"
    assert "text-success-ink" in classes(doc, ".stat-desc data")
    assert text(parse(~H|<.stat label="x" value="1" desc="Akku" />|), ".stat-desc") == "Akku"
  end

  test "description list" do
    assigns = %{}
    doc = parse(~H|<.description_list>
  <:item label="TER">0,22 %</:item>
</.description_list>|)
    assert text(doc, "dt") == "TER"
    assert "tabular-nums" in classes(doc, "dd")
  end

  test "bar draws a native progress and an SVG target marker without inline style" do
    assigns = %{}
    html = rendered_to_string(~H|<.bar label="Aktien" value={72} target={70} show_value />|)
    doc = LazyHTML.from_fragment(html)
    assert attr(doc, "progress", "value") == "72"
    assert attr(doc, "progress", "aria-label") == "Aktien"
    assert attr(doc, "rect", "x") == "70%"
    assert text(doc, "span.tabular-nums") == "72 %"
    refute html =~ "style="
  end

  test "bar draws the target at its exact share" do
    assigns = %{}
    assert attr(parse(~H|<.bar label="A" value={10} target={12.5} />|), "rect", "x") == "12.5%"

    assert attr(parse(~H|<.bar label="A" value={1} max={3} target={1} />|), "rect", "x") ==
             "33.333%"

    assert attr(parse(~H|<.bar label="A" value={1} target={130} />|), "rect", "x") == "100%"
    assert attr(parse(~H|<.bar label="A" value={1} target={-4} />|), "rect", "x") == "0%"
  end

  test "neutral bar stands alone in base-content" do
    assigns = %{}
    html = rendered_to_string(~H|<.bar label="Anteil" value={40} tone={:neutral} target={50} />|)
    doc = LazyHTML.from_fragment(html)
    assert classes(doc, "progress") == ~w(progress w-full setzkasten-progress-neutral)
    refute html =~ "style="

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert css =~
             ~r/\.progress\.setzkasten-progress-neutral \{\s*color: color-mix\(in oklab, var\(--color-base-content\) 70%, transparent\);/
  end

  test "a bar takes a chart series fill without an outline, in place of the tone" do
    for {color, fill} <- [{2, "chart-2-fill"}, {:other, "chart-other-fill"}, {{:seq, 3}, "seq-3"}] do
      assigns = %{color: color}
      doc = parse(~H|<.bar label="Solar" value={64} color={@color} tone={:error} show_value />|)
      assert classes(doc, "progress") == ["progress", "w-full", "text-#{fill}"]
    end
  end

  test "bar caps the bar at max but shows the real share" do
    assigns = %{}
    doc = parse(~H|<.bar label="Budget" value={112} tone={:error} show_value />|)
    assert attr(doc, "progress", "value") == "100"
    assert "progress-error" in classes(doc, "progress")
    assert text(doc, "span.tabular-nums") == "112 %"
  end

  test "avatar" do
    assigns = %{}
    doc = parse(~H|<.avatar initials="KD" size={:sm} />|)
    assert attr(doc, ".avatar", "aria-hidden") == "true"
    assert classes(doc, ".avatar > div") == ~w(bg-base-300 text-base-content w-8 rounded-field)
    doc = parse(~H|<.avatar initials="KD" tone={:primary} />|)
    assert "bg-primary" in classes(doc, ".avatar > div")
    doc = parse(~H|<.avatar icon="user" shape={:round} label="Person" />|)
    assert attr(doc, ".avatar", "role") == "img"
    assert "rounded-full" in classes(doc, ".avatar > div")
  end

  test "chart card frame with hook, summary and data disclosure" do
    assigns = %{}

    doc =
      parse(~H"""
      <.chart_card id="nw" title="Vermögen" hook="NetWorth" summary="steigt">
        <:data>
          <p>Werte</p>
        </:data>
      </.chart_card>
      """)

    assert attr(doc, "[role=img]", "aria-label") == "steigt"
    assert attr(doc, "#nw-chart", "phx-hook") == "NetWorth"
    assert attr(doc, "#nw-chart", "phx-update") == "ignore"
    # Chart.js resizes responsively inside a relative container that holds only the canvas.
    assert classes(doc, "#nw-chart") == ~w(relative h-full)
    assert count(doc, "#nw-chart > *") == 1
    # A flex row could not shrink the card below the canvas's last width.
    assert "min-w-0" in classes(doc, "section#nw")
    assert text(doc, "summary") == "Werte als Tabelle"

    doc =
      parse(~H"""
      <.chart_card
        id="nw"
        title="Vermögen"
        hook="NetWorth"
        summary="steigt"
        hook_attrs={%{"data-points" => "[1,2]"}}
        data-testid="card"
      />
      """)

    assert attr(doc, "#nw-chart", "data-points") == "[1,2]"
    assert attr(doc, "section#nw", "data-points") == nil
    assert attr(doc, "section#nw", "data-testid") == "card"

    assert count(parse(~H|<.chart_card id="x" title="t" summary="s" loading />|), ".skeleton") ==
             1
  end

  test "a chart card with height={:auto} lets a self-sizing inner block set its height" do
    assigns = %{}

    doc =
      parse(~H"""
      <.chart_card id="map" title="Ertrag" summary="Karte" height={:auto}>
        <svg viewBox="0 0 720 600" class="w-full h-auto"></svg>
      </.chart_card>
      """)

    assert classes(doc, "[role=img]") == ~w(flex flex-col)
    assert count(doc, "[role=img] > svg") == 1

    loading = parse(~H|<.chart_card id="m" title="t" summary="s" height={:auto} loading />|)
    assert classes(loading, "div:has(> .skeleton)") == ["h-64"]

    assert_raise ArgumentError, ~r/height=\{:auto\}/, fn ->
      parse(~H|<.chart_card id="c" title="t" summary="s" hook="Chart" height={:auto} />|)
    end
  end

  test "a chart card keeps daisyUI's card rules for figures and paragraphs off its content" do
    assigns = %{}

    doc =
      parse(~H"""
      <.chart_card id="map" title="Ertrag" summary="Karte" height={:auto}>
        <figure><svg viewBox="0 0 720 600"></svg></figure>
      </.chart_card>
      """)

    assert "setzkasten-chart-card" in classes(doc, "section#map")

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert css =~
             ~r/\.setzkasten-chart-card :where\(figure\) \{\s*display: block;\s*overflow: visible;\s*\}\s*\.setzkasten-chart-card :where\(p\) \{\s*flex-grow: 0;/
  end

  test "a chart card's subtitle sits under the title, actions stay at the end of the title row" do
    assigns = %{}

    doc =
      parse(~H"""
      <.chart_card id="pv" title="PV heute" subtitle="Leistung in Watt" summary="s">
        <:actions><button id="range">Tag</button></:actions>
        <svg></svg>
      </.chart_card>
      """)

    subtitle = "h2.card-title + p"
    assert text(doc, subtitle) == "Leistung in Watt"

    assert classes(doc, subtitle) ==
             ~w(text-sm text-base-content/70 max-w-prose wrap-anywhere)

    assert count(doc, ".card-body > div:first-child > div.min-w-0 > p") == 1
    assert count(doc, ".card-body > div:first-child > div:last-child > #range") == 1
    assert count(parse(~H|<.chart_card id="x" title="t" summary="s" />|), "h2 + p") == 0
  end

  test "share bar: flush segments in one rounded track, as wide as their values, in order" do
    assigns = %{
      segments: [
        %{label: "Waschmaschine", value: 412, color: 1, value_label: "412 W"},
        %{label: "Arbeitsplatz", value: 138, color: 2, value_label: "138 W"},
        %{label: "Aus", value: 0, color: 3, value_label: "0 W"},
        %{label: "Sonstige", value: 50, color: :other, value_label: "50 W"}
      ]
    }

    html =
      rendered_to_string(
        ~H|<.share_bar label="Steckdosen" value_label="600 W" segments={@segments} />|
      )

    refute html =~ "style="
    doc = LazyHTML.from_fragment(html)

    assert attr(doc, "[role=group]", "aria-labelledby") ==
             "#{attr(doc, "[role=group]", "id")}-label"

    assert text(doc, "[role=group] > div:first-child") =~ "600 W"

    assert Enum.all?(
             ~w(overflow-hidden rounded-box h-3),
             &(&1 in classes(doc, "div[aria-hidden]"))
           )

    parts = find(doc, "div[aria-hidden] svg > svg")
    assert LazyHTML.attribute(parts, "x") == ["0%", "68.667%", "91.667%"]
    assert LazyHTML.attribute(parts, "width") == ["68.667%", "23%", "8.333%"]
    # A 2px gap that shows the surface between neighbours, no outlines.
    assert doc |> find("div[aria-hidden] rect") |> LazyHTML.attribute("x") == ["0", "2", "2"]

    assert doc |> find("div[aria-hidden] rect") |> LazyHTML.attribute("class") ==
             ["fill-chart-1-fill", "fill-chart-2-fill", "fill-chart-other-fill"]

    # The legend keeps every segment in order, the empty one too, with its value.
    assert doc |> find("ul li span.tabular-nums") |> Enum.map(&LazyHTML.text/1) ==
             ["412 W", "138 W", "0 W", "50 W"]
  end

  test "share bar: the rest below max is empty track, values fall back to shares" do
    assigns = %{
      segments: [
        %{label: "Aktien", value: 30, color: 1},
        %{label: "Anleihen", value: 20, color: 6}
      ]
    }

    doc =
      parse(~H"""
      <.share_bar id="pf" label="Depot" segments={@segments} max={100} size={:sm} legend={false} />
      """)

    assert "h-2" in classes(doc, "div[aria-hidden]")
    parts = find(doc, "div[aria-hidden] svg > svg")
    assert LazyHTML.attribute(parts, "x") == ["0%", "30%", "50%"]
    assert LazyHTML.attribute(parts, "width") == ["30%", "20%", "50%"]

    assert attr(doc, "div[aria-hidden] svg > svg:last-child rect", "class") ==
             "fill-base-content/10"

    assert count(doc, "ul:not(.sr-only)") == 0

    assert doc |> find("ul.sr-only li") |> Enum.map(&LazyHTML.text/1) == [
             "Aktien: 30 %",
             "Anleihen: 20 %"
           ]
  end

  test "share bar: a whole of 0 shows the empty track, a negative value counts as 0" do
    assigns = %{}

    doc =
      parse(~H"""
      <.share_bar label="Steckdosen" segments={[%{label: "Aus", value: 0, color: 1}]} />
      """)

    assert attr(doc, "div[aria-hidden] svg > svg", "width") == "100%"
    assert attr(doc, "div[aria-hidden] rect", "class") == "fill-base-content/10"
    assert text(doc, "ul li span.tabular-nums") == "0 %"

    assigns = %{
      segments: [
        %{label: "Einspeisung", value: -20, color: 2},
        %{label: "Haus", value: 30, color: 1},
        %{label: "Akku", value: 10, color: 3}
      ]
    }

    doc = parse(~H|<.share_bar label="Leistung" segments={@segments} />|)
    parts = find(doc, "div[aria-hidden] svg > svg")
    assert LazyHTML.attribute(parts, "x") == ["0%", "75%"]
    assert LazyHTML.attribute(parts, "width") == ["75%", "25%"]

    assert doc |> find("ul li span.tabular-nums") |> Enum.map(&LazyHTML.text/1) ==
             ["0 %", "75 %", "25 %"]
  end

  test "share bar: an unknown colour raises, with or without the legend" do
    assigns = %{segments: [%{label: "A", value: 1, color: 9}]}

    for legend <- [true, false] do
      assigns = Map.put(assigns, :legend, legend)

      assert_raise KeyError, fn ->
        rendered_to_string(~H|<.share_bar label="A" segments={@segments} legend={@legend} />|)
      end
    end
  end

  test "the sequential ramp: five tokens per theme, for legend, bar and share bar" do
    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    for step <- 1..5 do
      # Light, both dark blocks and the @theme registration.
      assert length(String.split(css, "--color-seq-#{step}: oklch(")) == 5
    end

    assert css =~ ~r/@theme \{[^}]*--color-seq-1: [^}]*--color-seq-5: /

    assigns = %{}

    doc =
      parse(~H"""
      <.legend items={[
        %{label: "PM10", color: {:seq, 1}},
        %{label: "PM1", color: {:seq, 5}, marker: :line}
      ]} />
      """)

    assert "bg-seq-1" in classes(doc, "li:first-child span")
    assert "stroke-seq-5" in classes(doc, "li:last-child svg")

    bar = parse(~H|<.bar label="Feinstaub" value={40} color={{:seq, 3}} show_value />|)
    assert "text-seq-3" in classes(bar, "progress")

    doc =
      parse(~H"""
      <.share_bar label="Partikel" segments={[%{label: "PM10", value: 3, color: {:seq, 2}}]} />
      """)

    assert attr(doc, "rect", "class") == "fill-seq-2"
  end

  test "legend uses chart tokens" do
    assigns = %{}
    doc = parse(~H|<.legend items={[%{label: "A", color: 1}, %{label: "B", color: :error}]} />|)

    assert classes(doc, "li:first-child span") ==
             ~w(size-2.5 shrink-0 rounded-full bg-chart-1-fill)

    assert "bg-error-ink" in classes(doc, "li:last-child span")

    doc =
      parse(~H"""
      <.legend items={[
        %{label: "Sonstige", color: :other},
        %{label: "Rest", color: :other, marker: :line}
      ]} />
      """)

    assert "bg-chart-other-fill" in classes(doc, "li:first-child span")
    refute "border" in classes(doc, "li:first-child span")

    assert "stroke-chart-other" in classes(doc, "li:last-child svg")
  end

  test "the grouped rest has its own grey in light and in dark" do
    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert length(String.split(css, "--color-chart-other: oklch(64.00% 0.010 254.00);")) == 3
    assert length(String.split(css, "--color-chart-other: oklch(58.00% 0.010 254.00);")) == 3
  end

  test "legend items with a value line up in a grid, values right-aligned" do
    assigns = %{}

    doc =
      parse(~H"""
      <.legend items={[
        %{label: "Kühlschrank", color: 3, value_label: "86 W"},
        %{label: "Rest", color: :other}
      ]} />
      """)

    assert classes(doc, "ul") == ~w(setzkasten-legend-grid grid gap-x-6 gap-y-1 text-xs)

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert css =~
             "grid-template-columns: repeat(auto-fill, minmax(max(8rem, (100% - 3rem) / 3), 1fr));"

    assert attr(doc, "li:first-child span.truncate", "title") == "Kühlschrank"
    assert text(doc, "li:first-child span.tabular-nums") == "86 W"
    assert "shrink-0" in classes(doc, "li:first-child span.rounded-full")

    plain = parse(~H|<.legend items={[%{label: "A", color: 1}]} />|)
    assert classes(plain, "ul") == ~w(flex flex-wrap gap-x-4 gap-y-1 text-xs)
    assert count(plain, "span.tabular-nums") == 0
  end

  test "legend takes global attrs and line markers in the series' line colour" do
    assigns = %{}

    doc =
      parse(~H"""
      <.legend
        id="lg"
        items={[
          %{label: "Kurs", color: 1, marker: :line},
          %{label: "Einstand", color: :neutral, marker: :dashed},
          %{label: "Punkt", color: 2}
        ]}
      />
      """)

    assert attr(doc, "ul", "id") == "lg"
    assert "stroke-chart-1" in classes(doc, "li:nth-child(1) svg")
    assert attr(doc, "li:nth-child(1) line", "stroke-dasharray") == nil
    assert "stroke-base-content/70" in classes(doc, "li:nth-child(2) svg")
    assert attr(doc, "li:nth-child(2) line", "stroke-dasharray") == "4 2"
    assert attr(doc, "li:nth-child(2) svg", "aria-hidden") == "true"
    assert "rounded-full" in classes(doc, "li:nth-child(3) span")
  end

  test "lists and table bodies are focus fallbacks for removed rows" do
    assigns = %{}

    list = parse(~H|<.list id="l"><.list_row title="A" /></.list>|)
    assert attr(list, "ul.list", "data-focus-fallback") != nil

    table =
      parse(~H"""
      <.table id="t" rows={[%{id: 1}]}>
        <:col :let={r} label="Id">{r.id}</:col>
      </.table>
      """)

    assert attr(table, "tbody#t", "data-focus-fallback") != nil
  end

  test "list row menu returns focus to its toggle" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row id="r1" title="Herbst" navigate="/p/1">
        <:action label="Bearbeiten" icon="pencil" patch="/p/1/edit" />
        <:action label="Löschen" icon="trash-2" confirm="Löschen?" on_click="delete" />
      </.list_row>
      """)

    assert attr(doc, "details summary", "phx-keydown") =~ "focus_first"
    assert attr(doc, "details li a", "phx-keydown") =~ "focus_first"
    closest = ~s(["focus_first",{"to":{"closest":"details"}}])
    assert attr(doc, "details li a", "phx-click") =~ closest
    assert attr(doc, "details li button", "phx-click") =~ closest
    assert attr(doc, "details li button", "phx-click") =~ "confirm-delete"
  end

  test "list row titles and description list values break long strings" do
    assigns = %{}
    row = parse(~H|<.list_row title="a-very-long-hostname.example.com" navigate="/p/1" />|)
    assert "wrap-anywhere" in classes(row, ".list-col-grow a")
    plain = parse(~H|<.list_row title="a-very-long-hostname.example.com" />|)
    assert "wrap-anywhere" in classes(plain, ".list-col-grow p")
    doc = parse(~H|<.description_list>
  <:item label="Host">x</:item>
</.description_list>|)
    assert Enum.all?(~w(min-w-0 wrap-anywhere), &(&1 in classes(doc, "dd")))
  end

  test "a list row without on_click keeps phx-click and phx-target on the li" do
    assigns = %{myself: %Phoenix.LiveComponent.CID{cid: 3}}

    doc =
      parse(~H"""
      <.list><.list_row title="Herbst" phx-click="select" phx-target={@myself} /></.list>
      """)

    assert attr(doc, "li.list-row", "phx-click") == "select"
    assert attr(doc, "li.list-row", "phx-target") == "3"
  end

  test "list row with on_click renders the title as a button over the row" do
    assigns = %{myself: %Phoenix.LiveComponent.CID{cid: 3}}

    doc =
      parse(~H"""
      <.list>
        <.list_row title="Herbst" on_click="open" phx-target={@myself}>
          <:meta>Meta</:meta>
        </.list_row>
      </.list>
      """)

    assert attr(doc, ".list-col-grow button", "type") == "button"
    assert text(doc, ".list-col-grow button") == "Herbst"

    assert [%{"event" => "open", "target" => 3}] =
             pushes(attr(doc, ".list-col-grow button", "phx-click"))

    button = classes(doc, ".list-col-grow button")
    assert Enum.all?(~w(after:absolute after:inset-0 text-start), &(&1 in button))
    assert "focus-visible:after:outline-primary" in button
    assert "md:hover:bg-base-200" in classes(doc, "li.list-row")
    assert attr(doc, "li.list-row", "phx-target") == nil
    assert count(doc, ".list-col-grow p.font-medium") == 0

    doc = parse(~H|<.list_row title="Herbst" on_click={JS.push("open")} />|)
    assert [%{"event" => "open"}] = pushes(attr(doc, ".list-col-grow button", "phx-click"))
  end

  test "list row link rings the whole row on keyboard focus" do
    assigns = %{}
    doc = parse(~H|<.list_row title="Herbst" navigate="/p/1" />|)
    assert "focus-visible:after:outline-primary" in classes(doc, ".list-col-grow a")
    assert count(doc, ".list-col-grow button") == 0
  end

  test "list heading takes global attrs" do
    assigns = %{}
    doc = parse(~H|<.list_heading id="d-1" aria-live="polite">Heute</.list_heading>|)
    assert attr(doc, "li", "id") == "d-1"
    assert attr(doc, "li", "aria-live") == "polite"
  end

  defp css, do: File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

  defp ops(js), do: Enum.map(Jason.decode!(js), fn [op, args] -> {op, args} end)

  test "a dense list sizes its rows through a class on the list" do
    assigns = %{}
    assert "setzkasten-list-dense" in classes(parse(~H|<.list size={:dense}>x</.list>|), "ul")
    refute "setzkasten-list-dense" in classes(parse(~H|<.list>x</.list>|), "ul")

    assert css() =~
             ~r/\.setzkasten-list-dense > \.list-row \{\s*min-height: 3\.3125rem;\s*padding-block: 0\.375rem;/
  end

  test "a muted row quiets its title, leading content and trailing values" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Milch" on_click="add" muted>
        <:leading><.avatar initials="M" /></:leading>
        <:meta>Zuletzt am 12.10.</:meta>
        <:trailing>2 l</:trailing>
      </.list_row>
      """)

    title = classes(doc, ".list-col-grow button")
    assert "text-base-content/70" in title
    assert "font-normal" in title
    refute "font-medium" in title
    assert "opacity-70" in classes(doc, "li > div:first-child")
    assert "text-base-content/70" in classes(doc, "li > div:nth-child(3)")
    assert "md:hover:bg-base-200" in classes(doc, "li.list-row")

    plain = parse(~H|<.list_row title="Milch" navigate="/m">
  <:leading>x</:leading>
</.list_row>|)
    assert "font-medium" in classes(plain, ".list-col-grow a")
    refute "opacity-70" in classes(plain, "li > div:first-child")
  end

  test "a strong row sets its title in semibold, in a compact list too" do
    assigns = %{}

    for doc <- [
          parse(~H|<.list_row title="Bäckerei Krume" navigate="/k" strong />|),
          parse(~H|<.list size={:compact}>
  <.list_row on_click="show" strong>Krume</.list_row>
</.list>|),
          parse(~H|<.list size={:dense}><.list_row title="Krume" strong /></.list>|)
        ] do
      title = classes(doc, ".list-col-grow > :is(a, button, p)")
      assert "font-semibold" in title
      refute Enum.any?(title, &(&1 =~ ~r/font-(normal|medium)/))
    end

    assert_raise ArgumentError, ~r/strong or muted/, fn ->
      parse(~H|<.list_row title="Milch" strong muted />|)
    end
  end

  test "a strike exit row strikes its title on tap, before the app's own click" do
    assigns = %{myself: %Phoenix.LiveComponent.CID{cid: 3}}

    doc =
      parse(~H"""
      <.list_row id="item-1" title="Milch" exit={:strike} on_click="check" phx-target={@myself} />
      """)

    click = attr(doc, ".list-col-grow button", "phx-click")

    assert [{"dispatch", %{"event" => "setzkasten:strike", "to" => %{"closest" => "li"}}}, push] =
             ops(click)

    assert push == {"push", %{"event" => "check", "target" => 3}}
    assert text(doc, ".list-col-grow button > span.setzkasten-strike") == "Milch"

    doc =
      parse(~H"""
      <.list_row id="item-1" title="Milch" exit={:strike} on_click={JS.push("check")} />
      """)

    assert [{"dispatch", _}, {"push", %{"event" => "check"}}] =
             ops(attr(doc, ".list-col-grow button", "phx-click"))
  end

  test "a strike exit link row does not strike on tap, so a new-tab click leaves it as it is" do
    assigns = %{}

    for doc <- [
          parse(~H|<.list_row id="item-1" title="Milch" exit={:strike} patch="/l" />|),
          parse(~H|<.list_row id="item-1" title="Milch" exit={:strike} navigate="/l" />|),
          parse(~H|<.list_row id="item-1" title="Milch" exit={:strike} href="/l" />|)
        ] do
      assert attr(doc, "a", "phx-click") == nil
      assert text(doc, "a > span.setzkasten-strike") == "Milch"
      assert [{"dispatch", %{"event" => "setzkasten:exit"}}] = ops(attr(doc, "li", "phx-remove"))
    end
  end

  test "a strike exit row strikes and collapses when LiveView removes it" do
    assigns = %{}
    doc = parse(~H|<.list_row id="item-1" title="Milch" exit={:strike} />|)

    assert attr(doc, "li", "phx-hook") == "Setzkasten.Components.Data.RowExit"

    assert [{"dispatch", %{"event" => "setzkasten:exit", "blocking" => true}}] =
             ops(attr(doc, "li", "phx-remove"))

    assert text(doc, "p > span.setzkasten-strike") == "Milch"

    hook = colocated_js("Setzkasten.Components.Data")
    assert hook =~ "setzkasten:strike"
    assert hook =~ "getAnimations()"
    assert hook =~ "--setzkasten-row-height"

    assert css() =~ ~r/\n  \.setzkasten-struck \.setzkasten-strike \{\s*background-size: 100%/
    assert css() =~ ~r/@keyframes setzkasten-row-collapse \{/
    assert css() =~ ~r/\.setzkasten-row-collapse \{[^}]*animation: setzkasten-row-fade/
  end

  test "a strike exit row releases LiveView's hold once settled, at once on navigation" do
    hook = colocated_js("Setzkasten.Components.Data")
    assert hook =~ "e.detail && e.detail.done"
    assert hook =~ ~r/const timer = setTimeout\(done, \d+\)/
    assert hook =~ ~r/finally \{\s*clearTimeout\(timer\)\s*done\(\)/

    assert hook =~
             ~r/if \(main && !main\.el\.isConnected\) return\s*this\.restore\(\)\s*el\.classList\.add/
  end

  test "a strike exit row keeps its place in a :for list, where morphdom moves the rows below it" do
    hook = colocated_js("Setzkasten.Components.Data")
    assert hook =~ "new MutationObserver(() => this.remember())"
    assert hook =~ "this.observer.observe(parent, {childList: true})"
    assert hook =~ ~r/destroyed\(\) \{\s*this\.observer\.disconnect\(\)/
    assert hook =~ "this.prev = this.el.previousElementSibling"
    assert hook =~ "el.after(...ahead)"
  end

  test "a strike exit row hands focus inside it to the next row, the previous, the list or main" do
    assigns = %{}
    assert attr(parse(~H|<.list>x</.list>|), "ul", "data-focus-fallback") == ""

    hook = colocated_js("Setzkasten.Components.Data")

    assert hook =~
             ~r/if \(el\.contains\(document\.activeElement\)\) this\.refocus\(\)\s*el\.hidden = true/

    assert hook =~ ~s|closest("[data-focus-fallback]")|

    assert hook =~
             ~r/\[\.\.\.siblings\("nextElementSibling"\), \.\.\.siblings\("previousElementSibling"\)\]\.some\(focusIn\)/

    assert hook =~ ~s|scope && visible(scope) ? scope : document.getElementById("main")|
  end

  test "a list row has a single root, so LiveView skips unchanged rows in a diff" do
    assigns = %{}

    for rendered <- [
          ~H|<.list_row id="item-1" title="Milch" exit={:strike} on_click="check" />|,
          ~H|<.list_row title="Milch" />|
        ] do
      assert [%Phoenix.LiveView.Rendered{root: true}] = rendered.dynamic.(false)
    end
  end

  test "a row with :details is a disclosure: the title toggles a panel below the row" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row id="pay-1" title="Gehalt" trailing_on_phone={:title}>
        <:meta>Oktober</:meta>
        <:trailing><.amount value={312_450} /></:trailing>
        <:details>
          <p id="breakdown">Brutto</p>
        </:details>
      </.list_row>
      """)

    button = "li > .list-col-grow > button"
    assert attr(doc, button, "type") == "button"
    assert attr(doc, button, "aria-expanded") == "false"
    assert attr(doc, button, "aria-controls") == "pay-1-details"
    assert "after:inset-0" in classes(doc, button)

    assert attr(doc, "li > #pay-1-details", "hidden") == ""
    assert count(doc, "#pay-1-details #breakdown") == 1

    assert ops(attr(doc, button, "phx-click")) == [
             {"toggle_attr", %{"attr" => ["aria-expanded", "true", "false"]}},
             {"toggle_attr", %{"attr" => ["hidden", "hidden"], "to" => "#pay-1-details"}}
           ]

    # The chevron sits right after the trailing column, before actions; decorative.
    assert attr(doc, "li > .setzkasten-row-chevron", "aria-hidden") == "true"
    assert count(doc, "li > .setzkasten-row-chevron svg") == 1
    assert count(doc, "li > div:has(> data) + .setzkasten-row-chevron") == 1

    # Clicks and text in the panel stay off the title's overlay; no hover fill over it.
    panel = classes(doc, "#pay-1-details")
    assert Enum.all?(~w(relative z-10 row-start-2), &(&1 in panel))
    li = classes(doc, "li")
    assert "md:hover:not-has-[.setzkasten-row-details:hover]:bg-base-200" in li
    refute "md:hover:bg-base-200" in li

    open = parse(~H|<.list_row id="p" title="x" open>
  <:details>y</:details>
</.list_row>|)
    assert attr(open, "button", "aria-expanded") == "true"
    assert attr(open, "#p-details", "hidden") == nil
  end

  test "a details panel spans the title column to the end of the trailing column" do
    assigns = %{}

    plain =
      parse(~H"""
      <.list_row id="a" title="x">
        <:trailing>1</:trailing><:details>y</:details>
      </.list_row>
      """)

    assert Enum.all?(
             ~w(md:col-start-1 md:col-end-3 max-md:col-start-1 max-md:col-end-auto),
             &(&1 in classes(plain, "#a-details"))
           )

    led =
      parse(~H"""
      <.list_row id="b" title="x">
        <:leading>L</:leading>
        <:trailing>1</:trailing>
        <:trailing>2</:trailing>
        <:details>y</:details>
        <:action label="Bearbeiten" icon="pencil" navigate="/e" />
      </.list_row>
      """)

    panel = classes(led, "#b-details")
    assert Enum.all?(~w(md:col-start-2 md:col-end-5 max-md:col-start-2), &(&1 in panel))
    # Wrapped under the title on phones, the trailing line takes row 2 and the panel row 3.
    assert "max-md:row-start-3" in panel
    assert "max-md:row-[1/span_2]" in classes(led, ".setzkasten-row-chevron")

    bare = parse(~H|<.list_row id="c" title="x">
  <:details>y</:details>
</.list_row>|)
    assert Enum.all?(~w(md:col-start-1 md:col-end-2), &(&1 in classes(bare, "#c-details")))
    refute "max-md:row-start-3" in classes(bare, "#c-details")

    checked =
      parse(~H"""
      <.list_row id="d" title="x" on_check="pick" check_from={:sm}>
        <:trailing>1</:trailing>
        <:details>y</:details>
      </.list_row>
      """)

    assert Enum.all?(
             ~w(md:col-start-2 md:col-end-4 max-sm:col-start-1 sm:max-md:col-start-2),
             &(&1 in classes(checked, "#d-details"))
           )
  end

  test "a details row turns its chevron with aria-expanded and unfolds its panel, still under reduced motion" do
    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))

    assert css =~
             ~r/\.list-row:has\(> \.list-col-grow > \[aria-expanded="true"\]\) > \.setzkasten-row-chevron \{\s*rotate: 180deg;/

    [_, motion] =
      Regex.run(
        ~r/\.setzkasten-row-chevron \{\s*rotate: 180deg;\s*\}\s*@media \(prefers-reduced-motion: no-preference\) \{(.*?)\n  \}/s,
        css
      )

    assert motion =~
             ~r/\.setzkasten-row-chevron \{\s*transition: rotate var\(--setzkasten-duration\)/

    assert motion =~
             ~r/\.setzkasten-row-details:not\(\[hidden\]\) \{.*animation: setzkasten-enter/s
  end

  test "a list foot keeps room for the chevron of rows with :details" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list id="l">
        <:foot label="Summe" details>9</:foot>
      </.list>
      """)

    assert count(doc, "#l-foot > div.invisible[aria-hidden] > span.size-4") == 1

    plain =
      parse(~H"""
      <.list id="m">
        <:foot label="Summe">9</:foot>
      </.list>
      """)

    assert count(plain, "#m-foot .size-4") == 0
  end

  test "a row without :details renders as before: no chevron, panel or aria-expanded" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row id="r" title="x" on_click="open">
        <:trailing>1</:trailing>
      </.list_row>
      """)

    assert count(doc, ".setzkasten-row-chevron, .setzkasten-row-details") == 0
    assert attr(doc, "button", "aria-expanded") == nil
    assert attr(doc, "button", "aria-controls") == nil
    assert "md:hover:bg-base-200" in classes(doc, "li")
    assert [{"push", %{"event" => "open"}}] = ops(attr(doc, "button", "phx-click"))
  end

  test "a details row keeps its actions and checkbox, needs an id and takes no other target" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row id="e" title="x" on_check="pick">
        <:details>y</:details>
        <:action label="Löschen" icon="trash-2" on_click="delete" />
      </.list_row>
      """)

    assert count(doc, "input[type=checkbox]") == 1
    assert count(doc, "details.dropdown") == 1
    assert attr(doc, ".list-col-grow > button", "aria-expanded") == "false"

    assert [%Phoenix.LiveView.Rendered{root: true}] =
             ~H|<.list_row id="f" title="x">
  <:details>y</:details>
</.list_row>|.dynamic.(false)

    assert_raise ArgumentError, ~r/needs an id/, fn ->
      parse(~H|<.list_row title="x">
  <:details>y</:details>
</.list_row>|)
    end

    for target <- [%{navigate: "/a"}, %{patch: "/a"}, %{href: "/a"}, %{on_click: "open"}] do
      assigns = %{target: target}

      assert_raise ArgumentError, ~r/takes no navigate, patch, href or on_click/, fn ->
        parse(~H|<.list_row id="g" title="x" {@target}>
  <:details>y</:details>
</.list_row>|)
      end
    end
  end

  test "a row without exit has no remove transition, and exit needs an id" do
    assigns = %{}
    doc = parse(~H|<.list_row title="Milch" on_click="check" />|)
    assert attr(doc, "li", "phx-remove") == nil
    assert attr(doc, "li", "phx-hook") == nil
    assert [{"push", _}] = ops(attr(doc, "button", "phx-click"))
    assert count(doc, ".setzkasten-strike") == 0

    assert_raise ArgumentError, ~r/needs an id/, fn ->
      parse(~H|<.list_row title="Milch" exit={:strike} />|)
    end
  end

  test "amount can show the ISO code instead of the symbol" do
    assigns = %{}
    doc = parse(~H|<.amount value={110} currency="USD" currency_display={:code} />|)
    assert text(doc, "data") == "1,10 USD"
    assert text(parse(~H|<.amount value={110} currency="USD" />|), "data") == "1,10 $"
  end

  test "avatar shows a spinner while loading, keeping size and tone" do
    assigns = %{}
    doc = parse(~H|<.avatar initials="KD" tone={:success} size={:lg} loading label="Kim" />|)
    assert attr(doc, ".avatar", "aria-busy") == "true"
    assert attr(doc, ".avatar", "role") == "img"
    assert classes(doc, ".avatar > div") == ~w(bg-success text-success-content w-12 rounded-field)
    assert classes(doc, ".loading") == ~w(loading loading-spinner motion-reduce:hidden size-6)
    assert "motion-safe:hidden" in classes(doc, "svg.lucide")
    assert text(doc, ".avatar") == ""

    doc = parse(~H|<.avatar initials="KD" />|)
    assert attr(doc, ".avatar", "aria-busy") == nil
    assert count(doc, ".loading") == 0

    # Hidden from screen readers without a label, so no busy state that nobody hears.
    doc = parse(~H|<.avatar initials="KD" loading />|)
    assert attr(doc, ".avatar", "aria-hidden") == "true"
    assert attr(doc, ".avatar", "aria-busy") == nil
    assert count(doc, ".loading") == 1
  end

  test "a list's foot is a total row whose value ends where the rows' trailing column ends" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list>
        <.list_row title="Miete">
          <:trailing>−1.180 €</:trailing>
          <:action label="Bearbeiten" navigate="/e" /><:action label="Löschen" on_click="x" />
        </.list_row>
        <:foot label="Summe" actions={2} class="md:w-28">−1.180 €</:foot>
      </.list>
      """)

    foot = "ul.list > li:last-child"

    assert Enum.all?(
             ~w(list-row rounded-none font-semibold border-t),
             &(&1 in classes(doc, foot))
           )

    refute "order-last" in classes(doc, foot)
    assert text(doc, "#{foot} .list-col-grow") == "Summe"
    assert "md:w-28" in classes(doc, "#{foot} > div:nth-child(2)")
    assert count(doc, "#{foot} > div.invisible.md\\:flex > span.btn-square") == 2
    assert count(doc, "#{foot} > div.invisible.md\\:hidden > span.btn-square") == 1

    assert doc |> find("#{foot} > div.invisible") |> LazyHTML.attribute("aria-hidden") ==
             ~w(true true)

    doc =
      parse(~H"""
      <.list>
        <.list_row title="A" /><:foot label="Summe">1 €</:foot>
      </.list>
      """)

    assert count(doc, "li:last-child > div.invisible") == 0
  end

  test "a list's foot copies a menu={:always} column and the rows' actions_class" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list>
        <.list_row title="A" /><:foot label="Summe" menu={:always}>1 €</:foot>
      </.list>
      """)

    foot = "ul.list > li:last-child"
    assert count(doc, "#{foot} > div.invisible") == 1
    assert classes(doc, "#{foot} > div.invisible") == ["invisible"]

    doc =
      parse(~H"""
      <.list>
        <.list_row title="A" />
        <:foot label="Summe" actions={1} menu={:always} actions_class="lg:gap-2">1 €</:foot>
      </.list>
      """)

    assert Enum.all?(
             ~w(invisible hidden md:flex lg:gap-2),
             &(&1 in classes(doc, "#{foot} > div.invisible:nth-last-child(2)"))
           )

    refute "md:hidden" in classes(doc, "#{foot} > div.invisible:last-child")
  end

  test "a streamed list's foot takes an id from the list, so LiveView keeps it" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list id="bookings" phx-update="stream">
        <.list_row id="bookings-1" title="A" /><:foot label="Summe">1 €</:foot>
      </.list>
      """)

    assert attr(doc, "ul.list", "id") == "bookings"
    assert attr(doc, "ul.list > li:last-child", "id") == "bookings-foot"

    doc = parse(~H|<.list>
  <.list_row title="A" /><:foot label="Summe">1 €</:foot>
</.list>|)
    assert attr(doc, "ul.list > li:last-child", "id") == nil
  end

  test "list row keeps a short trailing value on the title line on phones" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Depot A" navigate="/p/1" trailing_on_phone={:title}>
        <:leading><.icon name="info" /></:leading>
        <:meta>2 Wertpapiere</:meta>
        <:trailing :let={place}>
          <.amount id={"value-#{place}"} value={949_047} />
          <span>+1,7 %</span>
        </:trailing>
      </.list_row>
      """)

    title = classes(doc, ".list-col-grow > div:has(> #value-title)")
    assert Enum.all?(~w(float-end flex-col items-end text-end md:hidden), &(&1 in title))
    # The float comes before the title, so the meta line takes the width below it.
    assert attr(doc, ".list-col-grow > :first-child #value-title", "id") == "value-title"
    column = classes(doc, "li > div:has(> #value-column)")
    assert "max-md:hidden" in column
    refute "max-md:row-start-2" in column
    refute "max-md:gap-y-1" in classes(doc, "li")

    doc =
      parse(~H"""
      <.list_row title="Depot A" navigate="/p/1" trailing_on_phone={:title}>
        <:trailing>1 €</:trailing>
        <:action label="Bearbeiten" icon="pencil" navigate="/p/1/edit" />
      </.list_row>
      """)

    # The ⋮ menu sits on the title line beside the value, not in the middle of the row.
    menu = classes(doc, "details.dropdown")
    assert Enum.all?(~w|max-md:self-start max-md:translate-y-[calc(0.5lh-50%)]|, &(&1 in menu))

    plain =
      parse(~H"""
      <.list_row title="Depot A"><:action label="Bearbeiten" navigate="/e" /></.list_row>
      """)

    refute "max-md:self-start" in classes(plain, "details.dropdown")
  end

  test "wrapped trailing lines align at the start on phones" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="T">
        <:trailing>
          <div class="text-end">1 €<br />2 %</div>
        </:trailing>
      </.list_row>
      """)

    assert "max-md:[&_.text-end]:text-start" in classes(doc, "li > div:has(> .text-end)")
  end

  test "meta separator never starts a line" do
    assigns = %{}
    html = rendered_to_string(~H|<p>2 Wertpapiere<.meta_sep />Konto</p>|)
    assert html == "<p>2 Wertpapiere\u2060\u00A0· Konto</p>"
    assert join_meta(["Referenzkonto", nil, "", "EUR"]) == "Referenzkonto\u2060\u00A0· EUR"
    # The same separator as <.meta_sep />.
    assert join_meta(["2 Wertpapiere", "Konto"]) == "2 Wertpapiere\u2060\u00A0· Konto"
    assert join_meta(["Referenzkonto", nil]) == "Referenzkonto"
    assert join_meta(["Referenzkonto", false && "geteilt"]) == "Referenzkonto"
  end

  test "description list emphasises strong items and the total" do
    assigns = %{}

    doc =
      parse(~H"""
      <.description_list>
        <:item label="Anfangswert" strong>10 €</:item>
        <:item label="Einzahlungen">5 €</:item>
        <:item label="Endwert" total>15 €</:item>
      </.description_list>
      """)

    [start, line, total] =
      doc |> find("dl > div") |> LazyHTML.attribute("class") |> Enum.map(&String.split/1)

    assert "font-semibold" in start
    refute "font-semibold" in line
    assert Enum.all?(~w(font-semibold border-t border-t-base-content/30), &(&1 in total))
    # Marked items stand out because the others drop to regular weight.
    refute doc |> find("dd") |> LazyHTML.attribute("class") |> Enum.any?(&(&1 =~ "font-medium"))

    plain = parse(~H|<.description_list>
  <:item label="TER">0,22 %</:item>
</.description_list>|)
    assert "font-medium" in classes(plain, "dd")
    # Facts are data: 14px like tables.
    assert "text-sm" in classes(plain, "dl")
  end

  test "a stat with an id carries the change hook on its value; without one, none" do
    assigns = %{}
    doc = parse(~H|<.stat id="pv" label="PV" value="1.234" unit="W" />|)
    assert attr(doc, ".stat", "id") == "pv"
    assert attr(doc, "#pv-value", "phx-hook") == "Setzkasten.Components.Data.LiveValue"
    assert text(doc, "#pv-value > span:first-child") == "1.234"

    assert count(parse(~H|<.stat label="PV" value="1" />|), "[phx-hook]") == 0

    assert count(parse(~H|<.stat id="pv" label="PV" value="1" animate={false} />|), "[phx-hook]") ==
             0
  end

  test "an animated amount needs an id and carries the change hook" do
    assigns = %{}
    doc = parse(~H|<.amount id="b" value={-7420} signed tone animate />|)
    assert attr(doc, "data", "phx-hook") == "Setzkasten.Components.Data.LiveValue"
    assert attr(parse(~H|<.amount value={1} />|), "data", "phx-hook") == nil

    assert_raise ArgumentError, ~r/needs an id/, fn ->
      parse(~H|<.amount value={1} animate />|)
    end
  end

  test "the change hook reads the motion tokens and has no glow" do
    hook = colocated_js("Setzkasten.Components.Data")
    assert hook =~ "--setzkasten-duration-count"
    refute hook =~ "glow"
    assert hook =~ "prefers-reduced-motion: reduce"

    css = File.read!(Path.expand("../../priv/static/setzkasten.css", __DIR__))
    assert css =~ "--setzkasten-duration-count: 500ms"
    refute css =~ "glow"
  end

  test "amount tone={:negative} marks negative and zero, leaves positive plain" do
    assigns = %{}

    assert classes(parse(~H|<.amount value={-1} tone={:negative} />|), "data")
           |> Enum.member?("text-error-ink")

    assert "text-base-content/70" in classes(
             parse(~H|<.amount value={0} tone={:negative} />|),
             "data"
           )

    assert "text-base-content/70" in classes(
             parse(~H|<.amount value={-0.4} decimals={0} tone={:negative} />|),
             "data"
           )

    positive = classes(parse(~H|<.amount value={500} tone={:negative} />|), "data")
    assert positive == ~w(tabular-nums whitespace-nowrap)
    assert "text-success-ink" in classes(parse(~H|<.amount value={500} tone />|), "data")
  end

  test "the sortable hook pushes the moved item's level event with section and index, never on touch" do
    hook = colocated_js("Setzkasten.Components.Data")
    assert hook =~ ~s|e.pointerType === "touch"|
    assert hook =~ "if (e.target.closest(FIELDS) || !this.event(item)) return"
    assert hook =~ "return el.dataset.sortEvent || this.el.dataset.sortEvent"
    assert hook =~ "this.pushEvent(d.event, {section, id: d.id, index}, done)"
    assert hook =~ "if (!d.lifted || !d.target) return this.release()"
    assert hook =~ "if (!prev && next.head) return null"
    assert hook =~ "if (section === d.section && index === from) return null"
  end

  test "the sortable hook leaves presses in an item's popover or dialog alone and keeps Escape from clicking" do
    hook = colocated_js("Setzkasten.Components.Data")
    assert hook =~ ~s|const LAYERS = "[popover], dialog"|
    assert hook =~ "if (layer && item.contains(layer)) return"
    assert hook =~ "if (pressed && this.swallow) this.hold(this.drag.pointer)"
    assert hook =~ ~s|if (e.type === "pointercancel") return this.release(false)|
    assert hook =~ "if (!box) return this.release()"
    assert hook =~ "if (this.drag === d) this.autoscroll()"
  end

  test "a sorted item lifts on base tokens, in the sidebar on its own" do
    assert css() =~
             ~r/\.setzkasten-sort-lifted \{[^}]*background-color: var\(--setzkasten-sort-fill, color-mix\(in oklab, var\(--color-base-content\) 8%, var\(--color-base-100\)\)\) !important/

    assert css() =~ ~r/\.setzkasten-sort-lifted \{[^}]*z-index: 2;/

    assert css() =~
             ~r/\.setzkasten-sidebar \{\s*--setzkasten-sort-fill: color-mix\(in oklab, var\(--color-sidebar-content\) 16%, var\(--color-sidebar\)\);/
  end

  test "the other items make room where a sorted item lands, positioned so table rows paint it" do
    assert colocated_js("Setzkasten.Components.Data") =~
             "if (d.target) this.makeRoom(all, at, box.height)"

    assert css() =~
             ~r/\.setzkasten-sorting \.setzkasten-sort-shifted \{\s*position: relative;\s*transition: translate var\(--setzkasten-duration-exit\) ease-out;/
  end

  test "a compact list has one-line 32px rows without dividers, 44px on touch screens" do
    assigns = %{}

    doc =
      parse(
        ~H|<.list size={:compact}><.list_row title="Bäckerei Krume" on_click="show" /></.list>|
      )

    assert "setzkasten-list-compact" in classes(doc, "ul")
    assert "[.setzkasten-list-compact>li_&]:font-normal" in classes(doc, ".list-col-grow button")

    assert css() =~
             ~r/\.setzkasten-list-compact > \.list-row \{\s*min-height: 2rem;\s*padding: 0 0\.5rem;\s*column-gap: 0\.5rem;\s*&::after \{\s*content: none;/

    assert css() =~
             ~r/\.setzkasten-list-compact > \.list-row > \.list-col-grow > :is\(a, button, p\) \{\s*display: block;\s*max-width: 100%;\s*overflow: hidden;\s*text-overflow: ellipsis;\s*white-space: nowrap;/

    assert css() =~
             ~r/@media \(pointer: coarse\) \{\s*\.setzkasten-list-compact > \.list-row \{\s*min-height: 2\.75rem;/
  end

  test "a row's title carries its name as a tooltip that only a compact row lifts under the pointer" do
    assigns = %{}

    doc =
      parse(
        ~H|<.list size={:compact}><.list_row title="Bäckerei Krume" on_click="show" /></.list>|
      )

    assert attr(doc, ".list-col-grow button > .setzkasten-row-name", "title") == "Bäckerei Krume"
    assert attr(doc, ".list-col-grow button", "title") == nil

    link = parse(~H|<.list_row title="Krume" navigate="/k" />|)
    assert attr(link, ".list-col-grow a > .setzkasten-row-name", "title") == "Krume"
    assert count(parse(~H|<.list_row>Krume</.list_row>|), ".setzkasten-row-name") == 0

    assert css() =~ ~r/\.setzkasten-row-name \{\s*pointer-events: none;/

    assert css() =~
             ~r/\.setzkasten-list-compact > \.list-row > \.list-col-grow \.setzkasten-row-name \{\s*position: relative;\s*z-index: 1;\s*pointer-events: auto;/
  end

  test "autofocus lands on the row's title button or link, not on the row" do
    assigns = %{}
    doc = parse(~H|<.list_row title="Krume" on_click="show" autofocus />|)
    assert attr(doc, ".list-col-grow button", "autofocus") != nil
    assert attr(doc, "li", "autofocus") == nil

    link = parse(~H|<.list_row title="Krume" navigate="/k" autofocus />|)
    assert attr(link, ".list-col-grow a", "autofocus") != nil

    assert attr(parse(~H|<.list_row title="Krume" on_click="show" />|), "button", "autofocus") ==
             nil
  end

  test "a row action with alert tells in the shared dialog, from its icon button and its menu entry" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Entwurf">
        <:action
          id="share"
          label="Teilen"
          icon="link"
          on_click="share"
          alert="Kein Link."
          alert_text="Weil."
        />
      </.list_row>
      """)

    for button <- ["#share", "#share-menu-item"] do
      assert attr(doc, button, "aria-haspopup") == "dialog"
      ops = Jason.decode!(attr(doc, button, "phx-click"))
      assert pushes(attr(doc, button, "phx-click")) == []
      assert ["set_attr", %{"attr" => ["hidden", ""], "to" => "#confirm-delete-confirm"}] in ops
    end

    plain =
      parse(
        ~H|<.list_row title="E"><:action id="p" label="Teilen" on_click="share" /></.list_row>|
      )

    assert attr(plain, "#p", "aria-haspopup") == nil
    assert attr(plain, "#p-menu-item", "aria-haspopup") == nil

    for {markup, message} <- [
          {~H|<.list_row title="E"><:action label="T" alert="a" confirm="b" /></.list_row>|,
           ~r/alert or confirm/},
          {~H|<.list_row title="E"><:action label="T" alert="a" navigate="/x" /></.list_row>|,
           ~r/must be a button/}
        ] do
      assert_raise ArgumentError, message, fn -> rendered_to_string(markup) end
    end
  end

  test "a framed list sits in a bordered box instead of between hairlines" do
    assigns = %{}
    framed = classes(parse(~H|<.list framed class="max-h-80">x</.list>|), "ul")

    assert Enum.all?(
             ~w(overflow-y-auto rounded-box border border-base-content/10 py-1 max-h-80),
             &(&1 in framed)
           )

    refute "border-y" in framed
    assert "border-y" in classes(parse(~H|<.list>x</.list>|), "ul")
    refute "border-y" in classes(parse(~H|<.list flush>x</.list>|), "ul")
  end

  test "a selected row takes the row-selected fill and start bar and marks its title current" do
    assigns = %{}
    doc = parse(~H|<.list_row title="Stadtwerke" on_click="show" selected />|)

    li = classes(doc, "li")
    assert "setzkasten-row-selected" in li
    refute "md:hover:bg-base-200" in li
    assert attr(doc, ".list-col-grow button", "aria-current") == "true"

    plain = parse(~H|<.list_row title="Stadtwerke" navigate="/s" />|)
    refute "setzkasten-row-selected" in classes(plain, "li")
    assert attr(plain, ".list-col-grow a", "aria-current") == nil

    assert attr(parse(~H|<.list_row title="S" selected />|), ".list-col-grow p", "aria-current") ==
             "true"

    assert css() =~
             ~r/\.list-row\.setzkasten-row-selected \{\s*border-radius: 0;\s*background-color: var\(--color-row-selected\);\s*box-shadow: inset 3px 0 0 var\(--color-selected\);\s*&:dir\(rtl\) \{\s*box-shadow: inset -3px 0 0 var\(--color-selected\);/
  end

  test "on_check puts a named checkbox before the leading content, its own target beside the title" do
    assigns = %{myself: %Phoenix.LiveComponent.CID{cid: 2}}

    doc =
      parse(~H"""
      <.list_row
        id="payee-7"
        title="Stadtwerke"
        on_click="show"
        checked
        on_check="toggle"
        phx-target={@myself}
      >
        <:leading><.avatar initials="S" /></:leading>
      </.list_row>
      """)

    check = "li > div:first-child > label > input[type=checkbox]"
    assert count(doc, check) == 1
    assert classes(doc, check) == ~w(checkbox checkbox-sm)
    assert attr(doc, check, "id") == "payee-7-check"
    assert attr(doc, check, "aria-label") == "„Stadtwerke“ auswählen"
    assert attr(doc, check, "checked") != nil
    assert pushes(attr(doc, check, "phx-click")) == [%{"event" => "toggle", "target" => 2}]
    assert count(doc, "li > div:first-child > label + div > .avatar") == 1
    assert count(doc, ".list-col-grow button input") == 0

    assert pushes(attr(doc, ".list-col-grow button", "phx-click")) == [
             %{"event" => "show", "target" => 2}
           ]

    label = classes(doc, "li > div:first-child > label")

    assert Enum.all?(
             ~w(relative z-10 after:absolute after:size-8 pointer-coarse:after:size-11),
             &(&1 in label)
           )

    assigns = Map.put(assigns, :js, JS.push("toggle", value: %{id: 7}))

    unchecked =
      parse(~H|<.list_row title="Stadtwerke" check_label="Stadtwerke wählen" on_check={@js} />|)

    assert attr(unchecked, "input[type=checkbox]", "checked") == nil
    assert attr(unchecked, "input[type=checkbox]", "aria-label") == "Stadtwerke wählen"

    assert pushes(attr(unchecked, "input[type=checkbox]", "phx-click")) == [
             %{"event" => "toggle", "value" => %{"id" => 7}}
           ]

    assert count(parse(~H|<.list_row title="S" />|), "input[type=checkbox]") == 0

    off =
      parse(~H"""
      <.list_row title="S" on_check={false}>
        <:trailing>x</:trailing>
      </.list_row>
      """)

    assert count(off, "input[type=checkbox]") == 0
    assert "max-md:col-start-1" in classes(off, "li > div:nth-child(2)")

    assert_raise ArgumentError, ~r/needs a title or a check_label/, fn ->
      rendered_to_string(~H|<.list_row on_check="toggle">S</.list_row>|)
    end
  end

  test "check_from hides the checkbox below a breakpoint, and an otherwise empty leading cell with it" do
    assigns = %{}

    doc =
      parse(~H"""
      <.list_row title="Stadtwerke" on_check="toggle" check_from={:sm}>
        <:trailing>x</:trailing>
      </.list_row>
      """)

    assert "max-sm:hidden" in classes(doc, "li > div:first-child")
    assert "max-sm:hidden" in classes(doc, "li > div:first-child > label")
    assert "max-sm:[--list-grid-cols:1fr]" in classes(doc, "li")
    trailing = classes(doc, "li > div:nth-child(3)")
    assert Enum.all?(~w(max-sm:col-start-1 sm:max-md:col-start-2), &(&1 in trailing))

    leading =
      parse(~H"""
      <.list_row title="Stadtwerke" on_check="toggle" check_from={:md}>
        <:leading>S</:leading>
      </.list_row>
      """)

    refute "max-md:hidden" in classes(leading, "li > div:first-child")
    assert "max-md:hidden" in classes(leading, "li > div:first-child > label")
    refute Enum.any?(classes(leading, "li"), &String.contains?(&1, "--list-grid-cols"))

    always = parse(~H|<.list_row title="S" on_check="toggle">
  <:trailing>x</:trailing>
</.list_row>|)
    refute "max-sm:hidden" in classes(always, "li > div:first-child")
    assert "max-md:col-start-2" in classes(always, "li > div:nth-child(3)")
  end
end
