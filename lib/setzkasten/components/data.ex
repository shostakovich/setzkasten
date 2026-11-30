defmodule Setzkasten.Components.Data do
  @moduledoc """
  Tables, lists, amounts, stats, fact lists, bars, avatars and the chart frame.

  `phx-hook="Setzkasten.Components.Data.Sortable"` on an element with an `id` lets its
  items be dragged into a new order with a mouse, trackpad or pen (touch does not drag):

    * an item is an element with `data-sort-id`; it pushes its own `data-sort-event`, else
      the container's. Items with the same event form a level, so one container can sort
      groups (`<tbody data-sort-event="move_group">`) and the rows within them;
    * `data-sort-section` groups a level's items; an item stays in its section;
    * a level with section heads (`data-sort-head="<section>"`, not draggable, its event as
      for items) lets items move between sections: a head starts its section and takes
      drops for it, also when the section is empty.

  A drop at a new place pushes `%{"id" => id, "section" => section, "index" => index}`: the
  target section (`nil` without one) and the 0-based index among its items without the moved
  one (rows of a collapsed section count); the item stays there until the reply renders the
  new order. Escape or a drop outside puts it back without an event.

  A drag starts after a 4px move, never on touch nor from an input or a popover or dialog
  inside the item; the click that ends it is swallowed. The item lifts and follows the
  pointer, the others slide over to make room where it lands, and the page or a scrolling
  ancestor scrolls near its edge.
  """
  use Phoenix.Component
  alias Phoenix.LiveView.ColocatedHook
  alias Phoenix.LiveView.JS
  alias Setzkasten.Format
  import Setzkasten.Components.Icons
  import Setzkasten.Click, only: [click_js: 2, entry_click: 2]
  import Setzkasten.Components.Overlays, only: [disclosure: 1]

  @show_from %{
    nil => nil,
    sm: "hidden sm:table-cell",
    md: "hidden md:table-cell",
    lg: "hidden lg:table-cell",
    xl: "hidden xl:table-cell",
    "2xl": "hidden 2xl:table-cell"
  }

  @hide_from %{
    nil => nil,
    sm: "sm:hidden",
    md: "md:hidden",
    lg: "lg:hidden",
    xl: "xl:hidden",
    "2xl": "2xl:hidden"
  }
  @block_from %{
    nil => nil,
    sm: "hidden sm:block",
    md: "hidden md:block",
    lg: "hidden lg:block",
    xl: "hidden xl:block",
    "2xl": "hidden 2xl:block"
  }
  @breakpoints [:sm, :md, :lg, :xl, :"2xl"]

  @flat "border-y border-base-content/10 max-sm:-mx-4"
  # Word joiner and no-break space glue the dot to the part before it; it breaks after.
  @meta_sep "\u2060\u00A0· "

  @doc """
  Class list for a table cell that appears from breakpoint `bp` on (`:sm`, `:md`, `:lg`,
  `:xl`, `:"2xl"`). Use it on `:foot` cells of columns with `show_from`.
  """
  def show_from(bp), do: Map.fetch!(@show_from, bp)

  @doc """
  A data table (`table tabular-nums`), as Phoenix's `<.table>` with streams, plus column
  priorities, group rows, a total row and an empty row. Text is 14px and the cell padding at
  the sides the same in every `size`, so the edges line up:

    * `:md` (default): 45px rows.
    * `:sm`: 8px instead of 12px above and below a cell, about 37px rows, for read-only data
      next to other content; rows grow with their content and are no touch targets.
    * `:dense`: data grids (a register, a budget). Rows are 36px on fine pointers and 44px on
      coarse ones; inputs, selects and buttons in cells are 32px high (44px on coarse
      pointers), so an editable row keeps the row height. Use it for rows that are targets
      (`row_link`, controls) or many rows to scan.

  Flat by default: the table sits on the page between `border-y` hairlines and
  runs edge to edge on phones. `flush` drops both for a card's `:list` slot or a modal.

  `:col` attrs: `label`, `hide_label` (the label for screen readers only, e.g. a column of
  marks), `align` (`:end` right-aligns with tabular figures), `show_from` (`:sm` … `:"2xl"`,
  hides the column below), `class`. `row_link` turns the first cell into a
  link stretched over the row; a row for which it returns `nil` has no link and no hover.
  `row_attrs` returns extra attributes for a row's `<tr>` (`aria-current`, `data-*`,
  `hidden`, …) as a map or keyword list, or `nil` for none; its `class` is added to the row's
  own classes, an `id` is dropped (`row_id` and streams own the row ids). A row with
  `aria-current` (the current row, e.g. the one open in a side panel or in edit) or
  `aria-selected="true"` (in a `role="grid"`) takes the `row-selected` fill and a 3px bar at
  its start. The bar belongs to the first cell, so such a table keeps its first column visible.
  Both get the row item, also with streams and `groups`. `groups` is a list of
  `%{id, label, rows}`, one `<tbody>` each. `:foot` holds the cells of the total row (use
  `show_from/1` on hidden columns).

  A group with `label: nil` has no head row, e.g. the main rows above a folding group.
  A group with `fold: :open` or `fold: :closed` (and a label) folds: its head row is a button
  (`aria-expanded`, `aria-controls` naming its `<tbody>`, a chevron, the number of rows) that
  shows and hides the rows in the browser, starting as given. The open state survives patches.
  Folded rows keep their part in the column widths (`visibility: collapse`), so the table does
  not shift when a group opens.

      <.table id="securities" groups={[
        %{id: "active", label: nil, rows: @active},
        %{id: "retired", label: "Ausgemustert", rows: @retired, fold: :closed}
      ]}>…</.table>

  `:action` entries are icon buttons in a narrow last column, as `list_row`'s from `md`, and
  take its action attrs (`label`, `icon`, `navigate`/`patch`/`href`/`method`, `on_click` with
  `phx-target`, `confirm` with `confirm_text` and `confirm_label`, `disabled`, `id`); each may
  be a value or `fn row -> value`. A row whose action has no target (all of them `nil`) leaves
  it out. With a mouse they show while the row is hovered, holds keyboard focus or is current,
  and keep their room otherwise, so no column shifts; touch screens show them always.
  `actions_show_from` hides the column below a breakpoint, e.g. where the row links to a
  detail page that has the action too. The column's header is `actions_label` for screen
  readers; group heads, the empty row and the total row span it.

      <.table id="securities" rows={@securities} row_link={&~p"/wertpapiere/\#{&1}"}
              actions_show_from={:md}>
        <:col :let={s} label="Wertpapier">{s.name}</:col>
        <:action label={&"Bearbeiten: \#{&1.name}"} icon="pencil"
                 patch={&~p"/wertpapiere/\#{&1}/bearbeiten"} id={&"edit-\#{&1.id}"} />
      </.table>

      <.table id="activity" rows={@entries} size={:sm} zebra>
        <:col :let={e} label="Datum">{e.date}</:col>
        <:col :let={e} label="Betrag" align={:end}><.amount value={e.amount} tone /></:col>
        <:empty><.empty_state icon="inbox">Noch keine Buchungen.</.empty_state></:empty>
      </.table>
  """
  attr :id, :string, required: true
  attr :rows, :any, default: []
  attr :groups, :list, default: nil
  attr :row_id, :any, default: nil
  attr :row_item, :any, default: &Function.identity/1
  attr :row_link, :any, default: nil, doc: "fn row -> path or nil, navigated on click"

  attr :row_attrs, :any,
    default: nil,
    doc: "fn row -> map or keyword list of `<tr>` attributes, or nil"

  attr :size, :atom, default: :md, values: [:md, :sm, :dense]
  attr :zebra, :boolean, default: false
  attr :flush, :boolean, default: false
  attr :class, :any, default: nil
  attr :rest, :global

  slot :col, required: true do
    attr :label, :string
    attr :hide_label, :boolean
    attr :align, :atom, values: [:start, :end]
    attr :show_from, :atom, values: @breakpoints
    attr :class, :any
  end

  attr :actions_label, :string, default: "Aktionen", doc: "the actions column's name"

  attr :actions_show_from, :atom,
    default: nil,
    values: [nil | @breakpoints],
    doc: "the actions column from this breakpoint on"

  attr :confirm_id, :string, default: "confirm-delete"

  slot :foot
  slot :empty

  slot :action, doc: "an icon button at the row's end; any attr may be `fn row -> value`" do
    attr :label, :any, required: true
    attr :icon, :string
    attr :navigate, :any
    attr :patch, :any
    attr :href, :any
    attr :method, :string
    attr :on_click, :any
    attr :"phx-target", :any
    attr :confirm, :any
    attr :confirm_text, :any
    attr :confirm_label, :any
    attr :disabled, :any
    attr :id, :any
  end

  def table(assigns) do
    if Enum.any?(assigns.groups || [], &(&1[:fold] && !&1[:label])) do
      raise ArgumentError, "a <.table> group with fold needs a label: its head row is the toggle"
    end

    assigns =
      assigns
      |> prepare_rows()
      |> assign(:span, length(assigns.col) + if(assigns.action == [], do: 0, else: 1))

    ~H"""
    <div class={["overflow-x-auto", !@flush && flat(), @class]} {@rest}>
      <table class={["table tabular-nums", size_class(@size), @zebra && "table-zebra"]}>
        <thead>
          <tr>
            <th :for={col <- @col} scope="col" class={col_class(col)}>
              <span :if={col[:hide_label]} class="sr-only">{col[:label]}</span>
              <%= if !col[:hide_label] do %>
                {col[:label]}
              <% end %>
            </th>
            <th :if={@action != []} scope="col" class={["w-0", show_from(@actions_show_from)]}>
              <span class="sr-only">{@actions_label}</span>
            </th>
          </tr>
        </thead>
        <tbody :if={@groups == nil} id={@id} phx-update={@stream? && "stream"} data-focus-fallback>
          {table_rows(assigns, @rows)}
          <tr :if={@empty != []} id={"#{@id}-empty"} class="hidden only:table-row">
            <td colspan={@span}>{render_slot(@empty)}</td>
          </tr>
        </tbody>
        <tbody
          :for={group <- @groups || []}
          id={"#{@id}-#{group.id}"}
          data-focus-fallback
          data-folded={group[:fold] == :closed}
        >
          <tr :if={group[:label]}>
            <th
              scope="colgroup"
              colspan={@span}
              class={[
                "bg-base-200 text-xs font-semibold",
                group[:fold] && "relative hover:bg-base-300"
              ]}
            >
              <button
                :if={group[:fold]}
                type="button"
                class={["group flex w-full cursor-pointer items-center text-start", stretched()]}
                aria-expanded={to_string(group[:fold] == :open)}
                aria-controls={"#{@id}-#{group.id}"}
                phx-click={toggle_group()}
              >
                <.icon
                  name="chevron-right"
                  class="-ms-0.5 me-1 size-3.5 shrink-0 transition-transform group-aria-expanded:rotate-90 motion-reduce:transition-none"
                />
                {group.label}
                <span class="ms-2 font-normal text-base-content/70 tabular-nums">
                  {length(group.rows)}
                </span>
              </button>
              <%= if !group[:fold] do %>
                {group.label}
              <% end %>
            </th>
          </tr>
          {table_rows(assigns, group.rows)}
        </tbody>
        <tfoot :if={@foot != []}>
          <tr class="font-semibold">
            {render_slot(@foot)}
            <td :if={@action != []} class={show_from(@actions_show_from)}></td>
          </tr>
        </tfoot>
      </table>
    </div>
    <script :type={ColocatedHook} name=".Sortable">
      const THRESHOLD = 4
      const EDGE = 48
      const EVENTS = ["pointermove", "pointerup", "pointercancel", "keydown", "scroll"]
      const MARKS = ["setzkasten-sort-lifted", "setzkasten-sort-shifted"]
      const FIELDS = "input, textarea, select, [contenteditable]"
      const LAYERS = "[popover], dialog"
      const HOLD = ["pointerdown", "pointerup", "pointercancel"]
      const MEMBERS = "[data-sort-id], [data-sort-head]"
      const centre = (box) => box.top + box.height / 2
      const scroller = (el) => {
        for (let p = el.parentElement; p && p !== document.body; p = p.parentElement) {
          const style = getComputedStyle(p)
          if (/auto|scroll/.test(style.overflowY) && p.scrollHeight > p.clientHeight) return p
          if (style.position === "fixed" || style.position === "sticky") return null
        }
        return document.scrollingElement
      }
      export default {
        mounted() {
          this.el.addEventListener("pointerdown", (e) => this.press(e))
          this.el.addEventListener("dragstart", (e) => {
            if (e.target.closest("[data-sort-id]")) e.preventDefault()
          })
        },
        // A patch drops the marks and the offset; the drag state is the hook's, so draw it again.
        updated() {
          if (this.drag && this.drag.lifted && !this.drag.pushed) this.render()
        },
        destroyed() {
          this.release()
        },
        event(el) {
          return el.dataset.sortEvent || this.el.dataset.sortEvent
        },
        press(e) {
          const item = e.target.closest("[data-sort-id]")
          if (this.drag || !item || !this.el.contains(item) || e.button !== 0 || e.pointerType === "touch") return
          if (e.target.closest(FIELDS) || !this.event(item)) return
          const layer = e.target.closest(LAYERS)
          if (layer && item.contains(layer)) return
          this.drag = {
            pointer: e.pointerId,
            id: item.dataset.sortId,
            event: this.event(item),
            section: item.getAttribute("data-sort-section"),
            startX: e.clientX,
            startY: e.clientY,
            x: e.clientX,
            y: e.clientY,
            grab: e.clientY - item.getBoundingClientRect().top,
            lifted: false,
            target: null
          }
          this.listener = (ev) => this.on(ev)
          for (const type of EVENTS) window.addEventListener(type, this.listener, true)
        },
        on(e) {
          const d = this.drag
          if (e.type === "keydown") {
            if (e.key !== "Escape") return
            if (d.lifted) e.preventDefault()
            return this.release()
          }
          if (e.type === "scroll") return d.lifted && this.render()
          if (e.pointerId !== d.pointer) return
          if (e.type === "pointercancel") return this.release(false)
          if (e.type === "pointerup") return this.drop()
          d.x = e.clientX
          d.y = e.clientY
          if (!d.lifted && Math.hypot(d.x - d.startX, d.y - d.startY) < THRESHOLD) return
          if (!d.lifted) this.lift()
          this.render()
          if (this.drag === d) this.autoscroll()
        },
        lift() {
          this.drag.lifted = true
          this.scroller = scroller(this.el)
          document.documentElement.classList.add("setzkasten-sorting")
          getSelection()?.removeAllRanges()
          // Without ids the patch reuses the elements in place, so the press's focus would land on another item.
          if (this.el.contains(document.activeElement)) document.activeElement.blur()
          // The click that ends a drag would follow the item's link or open its button.
          this.swallow = (e) => {
            e.preventDefault()
            e.stopPropagation()
          }
          window.addEventListener("click", this.swallow, true)
        },
        members() {
          const d = this.drag
          const level = [...this.el.querySelectorAll(MEMBERS)].filter((el) => this.event(el) === d.event)
          const across = level.some((el) => el.hasAttribute("data-sort-head"))
          return level
            .map((el) => {
              const head = el.hasAttribute("data-sort-head")
              return {el, head, section: el.getAttribute(head ? "data-sort-head" : "data-sort-section")}
            })
            .filter((m) => across || m.section === d.section)
        },
        clear() {
          for (const el of this.el.querySelectorAll(MEMBERS)) {
            el.classList.remove(...MARKS)
            el.style.removeProperty("translate")
          }
        },
        render() {
          const d = this.drag
          const all = this.members()
          const at = all.findIndex((m) => m.el.dataset.sortId === d.id)
          if (at < 0) return this.release()
          this.clear()
          const item = all[at].el
          const shown = all.filter((m) => m.el.getClientRects().length && getComputedStyle(m.el).visibility !== "collapse")
          for (const m of shown) m.box = m.el.getBoundingClientRect()
          const box = all[at].box
          if (!box) return this.release()
          const y = d.y - d.grab + box.height / 2
          item.style.translate = `0 ${d.y - d.grab - box.top}px`
          item.classList.add("setzkasten-sort-lifted")
          const area = this.el.getBoundingClientRect()
          const inside =
            d.x >= area.left && d.x <= area.right &&
            y >= shown[0].box.top - box.height / 2 && y <= shown[shown.length - 1].box.bottom + box.height / 2
          d.target = inside ? this.target(all, at, y) : null
          if (d.target) this.makeRoom(all, at, box.height)
        },
        // The members between the item's slot and the target move over, so the gap shows where it lands.
        makeRoom(all, at, height) {
          const {next} = this.drag.target
          const end = next ? all.indexOf(next) : all.length
          const [from, to, by] = end > at ? [at + 1, end, -height] : [end, at, height]
          for (const m of all.slice(from, to)) {
            if (!m.box) continue
            m.el.style.translate = `0 ${by}px`
            m.el.classList.add("setzkasten-sort-shifted")
          }
        },
        // Hidden members (a collapsed group's rows) count as above the slot, so a drop there appends.
        target(all, at, y) {
          const d = this.drag
          const others = all.filter((_, i) => i !== at)
          const stops = others.filter((m) => m.box)
          if (!stops.length) return null
          const k = stops.filter((m) => centre(m.box) < y).length
          const prev = stops[k - 1]
          const next = stops[k]
          if (!prev && next.head) return null
          const section = prev ? prev.section : next.section
          const end = next ? others.indexOf(next) : others.length
          const index = others.slice(0, end).filter((m) => !m.head && m.section === section).length
          const from = all.slice(0, at).filter((m) => !m.head && m.section === d.section).length
          if (section === d.section && index === from) return null
          return {next, prev, section, index}
        },
        autoscroll() {
          const d = this.drag
          if (!this.scroller) return
          const view = this.scroller === document.scrollingElement
            ? {top: 0, bottom: window.innerHeight}
            : this.scroller.getBoundingClientRect()
          const top = Math.max(view.top, 0) + EDGE
          const bottom = Math.min(view.bottom, window.innerHeight) - EDGE
          const over = d.y < top ? d.y - top : d.y > bottom ? d.y - bottom : 0
          d.speed = Math.max(-EDGE, Math.min(EDGE, over)) / 4
          if (!d.speed || this.frame) return
          const step = () => {
            this.frame = null
            if (this.drag !== d || !d.speed || d.pushed) return
            this.scroller.scrollBy(0, d.speed)
            this.frame = requestAnimationFrame(step)
          }
          this.frame = requestAnimationFrame(step)
        },
        // The item stays where it was dropped until the reply, which comes after the patch with the new order.
        drop() {
          const d = this.drag
          this.stopListening()
          if (!d.lifted || !d.target) return this.release()
          d.pushed = true
          const done = () => this.drag === d && this.release()
          this.timer = setTimeout(done, 5000)
          const {section, index} = d.target
          this.pushEvent(d.event, {section, id: d.id, index}, done)
        },
        stopListening() {
          if (this.listener) for (const type of EVENTS) window.removeEventListener(type, this.listener, true)
          this.listener = null
          cancelAnimationFrame(this.frame)
          this.frame = null
          const swallow = this.swallow
          this.swallow = null
          if (swallow) setTimeout(() => window.removeEventListener("click", swallow, true))
        },
        // The button is still down: its release would click what was pressed.
        hold(pointer) {
          const swallow = this.swallow
          this.swallow = null
          const end = (e) => {
            if (e.type !== "pointerdown" && e.pointerId !== pointer) return
            for (const type of HOLD) window.removeEventListener(type, end, true)
            setTimeout(() => window.removeEventListener("click", swallow, true))
          }
          for (const type of HOLD) window.addEventListener(type, end, true)
        },
        release(pressed = true) {
          if (pressed && this.swallow) this.hold(this.drag.pointer)
          this.stopListening()
          clearTimeout(this.timer)
          document.documentElement.classList.remove("setzkasten-sorting")
          this.clear()
          this.drag = null
        }
      }
    </script>
    """
  end

  defp prepare_rows(%{rows: %Phoenix.LiveView.LiveStream{}} = assigns) do
    row_item = assigns.row_item

    assign(assigns,
      row_id: assigns.row_id || fn {id, _item} -> id end,
      row_item: fn {_id, item} -> row_item.(item) end,
      stream?: true
    )
  end

  defp prepare_rows(assigns), do: assign(assigns, :stream?, false)

  defp table_rows(assigns, rows) do
    assigns = assign(assigns, :rows, rows)

    ~H"""
    <.table_row
      :for={row <- @rows}
      id={@row_id && @row_id.(row)}
      item={@row_item.(row)}
      col={@col}
      row_link={@row_link}
      row_attrs={@row_attrs}
      action={@action}
      actions_show_from={@actions_show_from}
      confirm_id={@confirm_id}
    />
    """
  end

  attr :id, :any, required: true
  attr :item, :any, required: true
  attr :col, :list, required: true
  attr :row_link, :any, required: true
  attr :row_attrs, :any, required: true
  attr :action, :list, required: true
  attr :actions_show_from, :atom, required: true
  attr :confirm_id, :string, required: true

  defp table_row(assigns) do
    {class, attrs} = tr_attrs(assigns.row_attrs, assigns.item)

    assigns =
      assign(assigns,
        path: assigns.row_link && assigns.row_link.(assigns.item),
        class: class,
        attrs: attrs,
        actions: row_actions(assigns.action, assigns.item)
      )

    ~H"""
    <tr
      id={@id}
      class={[@path && "relative row-hover has-[td:first-child>a:active]:bg-base-200", @class]}
      {@attrs}
    >
      <td :for={{col, i} <- Enum.with_index(@col)} class={col_class(col)}>
        <.link :if={i == 0 && @path} navigate={@path} class={["font-medium", stretched()]}>
          {render_slot(col, @item)}
        </.link>
        <%= if i > 0 || !@path do %>
          {render_slot(col, @item)}
        <% end %>
      </td>
      <td
        :if={@action != []}
        class={["setzkasten-row-actions w-0 py-0!", show_from(@actions_show_from)]}
      >
        <div class="relative z-10 flex justify-end gap-1">
          <.icon_action :for={action <- @actions} action={action} confirm_id={@confirm_id} />
        </div>
      </td>
    </tr>
    """
  end

  defp row_actions(actions, item) do
    for action <- actions,
        action = Map.new(action, &row_value(&1, item)),
        Enum.any?([:navigate, :patch, :href, :on_click], &action[&1]),
        do: action
  end

  defp row_value({key, fun}, item) when is_function(fun, 1) and key != :inner_block,
    do: {key, fun.(item)}

  defp row_value(pair, _item), do: pair

  # `row_attrs` of a row: nil adds nothing, `class` joins the row's classes, the id stays the
  # table's.
  defp tr_attrs(nil, _item), do: {nil, %{}}

  defp tr_attrs(fun, item) do
    {class, attrs} = (fun.(item) || %{}) |> Map.new() |> Map.pop(:class)
    {string_class, attrs} = Map.pop(attrs, "class")
    {[class, string_class], Map.drop(attrs, [:id, "id"])}
  end

  defp flat, do: @flat

  defp toggle_group do
    JS.toggle_attribute({"data-folded", ""}, to: {:closest, "tbody"})
    |> JS.toggle_attribute({"aria-expanded", "true", "false"})
  end

  # Not daisyUI's table-sm: its 12px text and narrower padding would not line up with :md.
  defp size_class(:md), do: nil
  defp size_class(:sm), do: "[&_:is(th,td)]:py-2"
  defp size_class(:dense), do: "setzkasten-table-dense"

  defp col_class(col) do
    [
      col[:align] == :end && "text-end tabular-nums whitespace-nowrap",
      Map.fetch!(@show_from, col[:show_from]),
      col[:class]
    ]
  end

  @doc """
  The separator of a meta line (header subtitle, stat note, `cell_sub`, list row meta): a
  middle dot that never starts a line. It is glued to the part before it (word joiner and
  no-break space) and breaks after it, so wrapped meta ends a line with "·". Write it without
  a space before it: `{@count} Wertpapiere<.meta_sep /><.amount value={@cash} />`. For plain
  strings use `join_meta/1`.
  """
  def meta_sep(assigns), do: ~H|{meta_sep_text()}|

  defp meta_sep_text, do: @meta_sep

  @doc """
  Joins the parts of a meta line with the separator of `meta_sep/1`, so the dot never starts a
  line. `nil`, `false` and `""` parts are left out, so an optional part (`cond && part`) leaves
  no dangling dot.

      join_meta(["IE00BK5BQT80", nil, "Langfristig"]) #=> "IE00BK5BQT80\u2060\u00A0· Langfristig"
  """
  def join_meta(parts) when is_list(parts) do
    parts |> Enum.reject(&(&1 in [nil, false, ""])) |> Enum.join(@meta_sep)
  end

  @doc """
  The values of hidden columns, repeated under the visible ones (`text-sm`, 70 %).
  `hide_from` hides it from that breakpoint; `show_from` shows it only from there.

      <.cell_sub hide_from={:lg}>{h.shares} Stück<.meta_sep /><.amount value={h.price} /></.cell_sub>
  """
  attr :hide_from, :atom, default: nil, values: [nil | @breakpoints]
  attr :show_from, :atom, default: nil, values: [nil | @breakpoints]
  attr :class, :any, default: nil
  slot :inner_block, required: true

  def cell_sub(assigns) do
    ~H"""
    <div class={[
      "text-sm font-normal text-base-content/70",
      Map.fetch!(hide_from_classes(), @hide_from),
      Map.fetch!(block_from_classes(), @show_from),
      @class
    ]}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  defp hide_from_classes, do: @hide_from
  defp block_from_classes, do: @block_from

  @doc """
  A daisyUI `list`. Flat by default (between `border-y` hairlines, edge to edge on phones);
  `flush` for a card's `:list` slot. Supports streams via `phx-update="stream"` and `id`.

      <.list id="posts" phx-update="stream">
        <.list_row :for={{id, post} <- @streams.posts} id={id} title={post.title} navigate={~p"/posts/\#{post}"}>
          <:meta>Geändert am 07.10.2026</:meta>
        </.list_row>
      </.list>

  `:foot` is a total row ("Summe") under the rows, its value at the end of the rows' trailing
  column. When the rows have `:action`s, give the foot their count (`actions`, the buttons the
  rows show from `md`), `menu` and `actions_class`: it keeps an invisible copy of that column,
  so the value lines up from `md`, on phones with the rows' `trailing_on_phone={:title}`. Its
  `class` goes on the value, as a trailing's does (`md:w-40`). When the rows have `:details`,
  `details` keeps room for their chevron as well. It takes the list's `id` with `-foot`, so in
  a stream LiveView keeps it and adds rows above it.

  `size={:dense}` makes every row 53px tall, as a one-line `:md` row, also with one meta line
  or a 40px leading tile, e.g. for a shopping list. `size={:compact}` makes one-line picker
  rows for a list in a dialog pane: 32px (44px on touch screens), tight padding, no dividers,
  the title in regular weight on one line, cut off with an ellipsis; under the pointer the
  `title` shows whole as a tooltip. A trailing value stays on that line with
  `trailing_on_phone={:title}`.

  `framed` sets the list in a bordered box instead of between hairlines, e.g. a picker list
  beside a form; it scrolls once its height is limited (`max-h-80`, or `min-h-0 flex-1` in a
  flex column). Its rows take no `:action`s: below `md` (and with `menu={:always}`) they fold
  into a `⋮` menu, which the scroll box would cut off.

      <.list id="payees" size={:compact} framed class="min-h-0 flex-1">
        <.list_row :for={p <- @payees} id={"payee-\#{p.id}"} title={p.name} selected={p.id == @shown}
                   on_click={JS.push("show", value: %{id: p.id})}
                   checked={p.id in @selection} on_check={JS.push("toggle", value: %{id: p.id})} />
      </.list>

      <.list>
        <.list_row :for={b <- @bookings} title={b.title}>…<:action label="Löschen" … /></.list_row>
        <:foot label="Summe" actions={1}><.amount value={@total} /></:foot>
      </.list>
  """
  attr :id, :string, default: nil
  attr :size, :atom, default: :md, values: [:md, :dense, :compact]
  attr :flush, :boolean, default: false
  attr :framed, :boolean, default: false, doc: "in a bordered box that scrolls when limited"
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  slot :foot, doc: "a total row whose value lines up with the rows' trailing column" do
    attr :label, :string, required: true
    attr :actions, :integer, doc: "the action buttons the rows show from `md`"
    attr :menu, :atom, values: [:responsive, :always], doc: "as the rows' `menu`"
    attr :actions_class, :any, doc: "as the rows' `actions_class`"
    attr :class, :any, doc: "on the value, as on a row's `:trailing`"
    attr :details, :boolean, doc: "the rows have `:details`: keeps room for their chevron"
  end

  def list(assigns) do
    ~H"""
    <ul
      id={@id}
      class={[
        "list",
        list_size_class(@size),
        cond do
          @framed -> "overflow-y-auto rounded-box border border-base-content/10 py-1"
          @flush -> nil
          true -> flat()
        end,
        @class
      ]}
      data-focus-fallback
      {@rest}
    >
      {render_slot(@inner_block)}
      <li
        :for={{foot, i} <- Enum.with_index(@foot)}
        id={@id && foot_id(@id, i)}
        class="list-row items-center rounded-none border-t border-base-content/30 font-semibold"
      >
        <div class="list-col-grow min-w-0">{foot.label}</div>
        <div class={["flex items-center justify-end gap-2 text-end tabular-nums", foot[:class]]}>
          {render_slot(foot)}
        </div>
        <div :if={foot[:details]} class="invisible flex" aria-hidden="true">
          <span class="block size-4"></span>
        </div>
        <div
          :if={(foot[:actions] || 0) > 0}
          class={["invisible hidden gap-1 md:flex", foot[:actions_class]]}
          aria-hidden="true"
        >
          <span :for={_ <- 1..foot[:actions]//1} class="btn btn-ghost btn-sm btn-square"></span>
        </div>
        <div
          :if={(foot[:actions] || 0) > 0 or foot[:menu] == :always}
          class={["invisible", foot[:menu] != :always && "md:hidden"]}
          aria-hidden="true"
        >
          <span class="btn btn-ghost btn-sm btn-square"></span>
        </div>
      </li>
    </ul>
    """
  end

  defp list_size_class(:md), do: nil
  defp list_size_class(:dense), do: "setzkasten-list-dense"
  defp list_size_class(:compact), do: "setzkasten-list-compact"

  defp foot_id(id, 0), do: "#{id}-foot"
  defp foot_id(id, i), do: "#{id}-foot-#{i}"

  @doc "A group heading inside `<.list>` (e.g. a date). Global attrs (`id`, …) land on the `<li>`."
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def list_heading(assigns) do
    ~H"""
    <li class={["px-4 pt-4 text-xs font-semibold text-base-content/70", @class]} {@rest}>
      {render_slot(@inner_block)}
    </li>
    """
  end

  @doc """
  A list row: `:leading` (plush, icon, avatar), title (`title` or the inner block,
  `font-medium`), `:meta` (70 %, truncates; each `:meta` is a line of its own), `:trailing`
  (value, amount, badge) and `:action` entries. With `navigate`/`patch`/`href` the title link covers the row, which takes a light
  fill under the pointer (no chevron: the row's title and its hover say it opens). With
  `on_click` instead (an event name with `phx-target={@myself}`, or a `%JS{}` that carries its
  own target: `JS.push("open", target: @myself)`) the
  title is a `<button type="button">` that covers the row the same way, e.g. to open a dialog.
  Keyboard focus rings the whole row. Without `on_click`, `phx-click` and `phx-target` stay on
  the `<li>`. An event name in `on_click` or `on_check` sends no `phx-value-*` given to the row
  (they land on the `<li>`, and LiveView reads them from the clicked title or checkbox only), so
  an event that needs the row's id takes `JS.push("show", value: %{id: id})`.

  Actions are icon buttons from `md` and fold into a `⋮` menu below (Escape and choosing an
  entry return focus to the `⋮` button). `menu={:always}` uses the `⋮` menu at every width,
  e.g. when the actions are rare or destructive and should not sit on every row. Each `:action` takes
  `label`, `icon`, a target (`navigate`/`patch`/`href`, or `on_click` as event name or
  `%JS{}`; `phx-target={@myself}` sends an event name to a live component, a `%JS{}` carries
  its own target), and optionally `confirm` (+ `confirm_text`, `confirm_label`) for the shared
  confirmation dialog, or `alert` (+ `alert_text`) to tell there instead of running `on_click`
  (see `<.button alert>`; it raises with `confirm` and on a link), `danger` (red in the menu),
  `disabled` and `id` (the icon button; the
  menu entry gets `<id>-menu-item`, the `⋮` button of a row with `id` gets `<row id>-menu-toggle`).
  `title` also names the actions for screen readers (`"Bearbeiten: Herbst"`, menu
  `"Aktionen: Herbst"`).

  Below `md` the `:trailing` content (a badge, a value) moves into a second line under the
  title and meta, so the title keeps the width next to the `⋮` menu and the chevron. With
  `trailing_on_phone={:meta}` it goes to the end of the meta line instead (a status that is
  only there now and then, so rows keep two lines), and wraps below it only when the line is
  full, so neither gets cut; it then renders twice and receives where
  (`:meta`, `:column`) for unique ids. With `trailing_on_phone={:title}` a short value (an
  amount, optionally with a small second line such as a percentage) stays at the end of the
  title line, its lines right-aligned to each other, and the meta line takes the full width
  below it (or sits beside the second line), as in a bank statement; it renders twice, with
  `:title` and `:column`. Wrapped below the title (the default), the trailing lines align at
  the start, also where the content carries `text-end` for the column. `<:trailing class="md:w-40 md:justify-start">` gives the
  trailing column a fixed width, so badges line up from row to row even when most rows have none.

  With `menu={:always}` an action marked `inline` still shows as an icon button from `md`
  (e.g. move up and down), the others only in the `⋮` menu. `actions_class` sets the width of
  the icon buttons' column (e.g. `md:w-20 justify-end`), so trailing columns line up across
  lists whose rows have a different number of actions.

  `selected` marks the row shown beside the list (a picker's current row): the row-selected
  fill with a 3px bar at its start, as a table's current row, and `aria-current="true"` on the
  title. `on_check` (an event name with `phx-target`, or a `%JS{}`) puts a checkbox before
  `:leading`, `checked` its state, for a selection of several rows; it is its own target beside
  the title's, with a hit area of 32px (44px on touch screens). Its name is `check_label`,
  by default „<title>“ auswählen. `check_from` (`:sm`, `:md`) shows it only from that width,
  e.g. on phones only while picking. `autofocus` goes on the title's link or button, e.g. for
  the row a picker dialog opens on.

  `muted` quiets a done or secondary row: the title takes the meta's 70 % at normal weight,
  trailing values follow it, the leading content fades. Hover and tap stay as they are.
  `strong` is its counterpart: the title in semibold at every size, compact included, e.g. for
  payees that have rename rules. A row is not both.

  `exit={:strike}` (needs `id`) animates every row LiveView removes, in a stream or a `:for` list:
  the title strikes through (if not yet struck), then the row collapses in its place, and LiveView
  applies the next patches once it is gone. That includes rows that only leave the view (a stream
  reset for a filter, a stream `limit`), so use it on lists whose rows leave by being done, e.g.
  checked-off items. A tap on an `on_click` title strikes at once, before the app's own click
  runs; a link row's tap opens its page and does not strike. On a live navigation the rows go at
  once. A row the server keeps stays struck until it renders the row again. The row's colocated
  hook holds its removal, so the app must register Setzkasten's hooks (README step 3); otherwise
  LiveView waits for the hook.

      <.list_row :for={{id, item} <- @streams.items} id={id} title={item.name} exit={:strike}
                 on_click={JS.push("check", value: %{id: item.id})} />

  A `:details` slot (needs `id`) makes the row a disclosure: the title becomes a button over
  the row with `aria-expanded`, a chevron at the end of the row's content turns with it, and a
  tap anywhere on the row (but its actions and checkbox) opens or closes a panel below it, in
  the same `<li>`. The panel runs from the title's column to the end of the trailing column,
  so a breakdown with right-aligned values (a `<.description_list>`) lines up under the row's
  trailing amount; on phones, where the trailing content moves into the title's column, it
  takes that column. Clicks and text in the panel leave the row as it is, and the pointer's
  fill stays off it. `open` sets the state the row renders in; once the user toggles the row
  it is theirs and survives LiveView patches (the toggle is a sticky JS command). The row takes no
  `navigate`, `patch`, `href` or `on_click` beside it; actions and `on_check` stay. Its `id`
  becomes a `#id-details` selector: a plain CSS identifier, without `.` or `:`. The server's
  `open` is followed until the first tap on the row, not after it.

  The chevron is a column of its own, so in a list that mixes rows with and without
  `:details` their trailing values end 2rem apart: give such a list's rows a `:details` each
  (or none). A `:foot` under them keeps room for it with `details`.

      <.list_row :for={p <- @payments} id={"payment-\#{p.id}"} title={p.name} trailing_on_phone={:title}>
        <:meta>{p.date}</:meta>
        <:trailing><.amount value={p.net} /></:trailing>
        <:details>
          <.description_list>
            <:item label="Brutto"><.amount value={p.gross} /></:item>
            <:item label="Steuern"><.amount value={-p.tax} /></:item>
          </.description_list>
        </:details>
      </.list_row>

      <.list_row title={post.title} navigate={~p"/posts/\#{post}"}>
        <:leading><.icon name="file-text" class="size-5 text-base-content/70" /></:leading>
        <:meta>{join_meta(["Geändert am 07.10.2026", "1.240 Wörter"])}</:meta>
        <:trailing><.badge tone={:success}>Veröffentlicht</.badge></:trailing>
        <:action label="Bearbeiten" icon="pencil" navigate={~p"/posts/\#{post}/edit"} />
        <:action label="Löschen" icon="trash-2" danger confirm="Post löschen?"
                 on_click={JS.push("delete", value: %{id: post.id})} />
      </.list_row>
  """
  attr :id, :string, default: nil
  attr :title, :string, default: nil
  attr :navigate, :string, default: nil
  attr :patch, :string, default: nil
  attr :href, :string, default: nil
  attr :on_click, :any, default: nil, doc: "event name or `%JS{}`; the title becomes a button"

  attr :"phx-target", :any,
    default: nil,
    doc: "for an event name in `on_click`; without `on_click` it stays on the `<li>`"

  attr :actions_label, :string, default: "Aktionen"
  attr :menu, :atom, default: :responsive, values: [:responsive, :always]
  attr :trailing_on_phone, :atom, default: :line, values: [:line, :meta, :title]
  attr :actions_class, :any, default: nil, doc: "the icon buttons' column, e.g. a fixed width"
  attr :confirm_id, :string, default: "confirm-delete"
  attr :muted, :boolean, default: false, doc: "a done or secondary row"
  attr :strong, :boolean, default: false, doc: "the title in semibold, at every size"

  attr :selected, :boolean,
    default: false,
    doc: "the current row: fill, start bar, `aria-current`"

  attr :checked, :boolean, default: false, doc: "the checkbox's state, with `on_check`"
  attr :on_check, :any, default: nil, doc: "event name or `%JS{}`; adds a leading checkbox"
  attr :check_label, :string, default: nil, doc: "the checkbox's name; „<title>“ auswählen"
  attr :check_from, :atom, default: nil, values: [nil, :sm, :md]
  attr :autofocus, :boolean, default: false, doc: "on the title's link or button"
  attr :exit, :atom, default: :none, values: [:none, :strike], doc: "`:strike` needs `id`"
  attr :open, :boolean, default: false, doc: "with `:details`: open on first render"
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block
  slot :leading
  slot :meta
  slot :details, doc: "a panel below the row that the row opens and closes; needs `id`"

  slot :trailing do
    attr :class, :any
  end

  slot :action do
    attr :label, :string, required: true
    attr :icon, :string
    attr :navigate, :string
    attr :patch, :string
    attr :href, :string
    attr :method, :string
    attr :on_click, :any
    attr :"phx-target", :any, doc: "for an event name in `on_click`, e.g. `@myself`"
    attr :confirm, :string
    attr :confirm_text, :string
    attr :confirm_label, :string
    attr :alert, :string, doc: "a message in place of `on_click`, with a single OK"
    attr :alert_text, :string
    attr :danger, :boolean
    attr :disabled, :boolean, doc: "e.g. Move up on the first row; keeps its place"
    attr :id, :string, doc: "id of the icon button; the menu entry gets `<id>-menu-item`"
    attr :inline, :boolean, doc: "with `menu={:always}`: also an icon button from `md`"
  end

  def list_row(%{on_check: false} = assigns), do: assigns |> assign(:on_check, nil) |> list_row()

  def list_row(%{exit: :strike, id: nil}) do
    raise ArgumentError,
          "<.list_row exit={:strike}> needs an id: LiveView hooks run on elements with one"
  end

  def list_row(%{details: [_ | _], id: nil}) do
    raise ArgumentError,
          "<.list_row> with :details needs an id: the title names its panel by it"
  end

  def list_row(%{details: [_ | _]} = assigns)
      when not is_nil(assigns.navigate) or not is_nil(assigns.patch) or
             not is_nil(assigns.href) or not is_nil(assigns.on_click) do
    raise ArgumentError,
          "<.list_row> with :details opens its panel on a tap; it takes no navigate, patch, href or on_click"
  end

  def list_row(%{strong: true, muted: true}) do
    raise ArgumentError, "<.list_row> is strong or muted, not both"
  end

  def list_row(%{on_check: check, check_label: nil, title: nil}) when not is_nil(check) do
    raise ArgumentError,
          "<.list_row on_check> needs a title or a check_label to name its checkbox"
  end

  def list_row(assigns) do
    Enum.each(assigns.action, &plain_alert!/1)
    link? = Enum.any?([assigns.navigate, assigns.patch, assigns.href])

    details? = assigns.details != []

    assigns =
      assigns
      |> assign_check()
      |> assign(
        link?: link?,
        details?: details?,
        details_id: details? && "#{assigns.id}-details",
        title_click:
          if(details?, do: toggle_details(assigns.id), else: title_click(assigns, link?)),
        title_class: title_class(assigns),
        menu_label:
          if(assigns.title,
            do: "#{assigns.actions_label}: #{assigns.title}",
            else: assigns.actions_label
          ),
        wrap?: assigns.trailing != [] and assigns.trailing_on_phone == :line,
        meta_lines: meta_lines(assigns),
        meta_trailing?: assigns.trailing != [] and assigns.trailing_on_phone == :meta,
        title_trailing?: assigns.trailing != [] and assigns.trailing_on_phone == :title,
        inline_actions:
          if(assigns.menu == :always,
            do: Enum.filter(assigns.action, & &1[:inline]),
            else: assigns.action
          ),
        grow_column:
          grow_column(assigns.leading != [] or assigns.on_check != nil, assigns.leading, assigns)
      )

    ~H"""
    <script :type={ColocatedHook} name=".RowExit">
      const settled = (animations) => Promise.all(animations.map((a) => a.finished.catch(() => null)))
      const FOCUSABLE = "a[href], button:not([disabled]), input:not([disabled], [type=hidden]), select:not([disabled]), textarea:not([disabled]), summary, [tabindex]:not([tabindex='-1'])"
      const visible = (el) => el.getClientRects().length > 0
      const focusIn = (row) => {
        if (row.classList.contains("setzkasten-row-collapse") || !visible(row)) return false
        const target = [...row.querySelectorAll(FOCUSABLE)].find(visible)
        if (target) target.focus()
        return !!target
      }
      export default {
        mounted() {
          // Not a JS command: those stick across patches, and a row the server renders again drops its strike.
          this.el.addEventListener("setzkasten:strike", () => this.el.classList.add("setzkasten-struck"))
          this.el.addEventListener("setzkasten:exit", (e) => this.exit((e.detail && e.detail.done) || (() => {})))
          this.observer = new MutationObserver(() => this.remember())
          this.remember()
        },
        destroyed() {
          this.observer.disconnect()
        },
        // Runs after each patch, so exit() inside the next one still sees the neighbour from before it.
        remember() {
          const parent = this.el.parentNode
          if (parent !== this.parent) {
            this.observer.disconnect()
            if (parent) this.observer.observe(parent, {childList: true})
            this.parent = parent
          }
          this.prev = this.el.previousElementSibling
        },
        // morphdom moves the rows below in front of a removed row when comments or text sit between rows.
        restore() {
          const el = this.el
          if (el.parentNode !== this.parent || (this.prev && this.prev.parentNode !== this.parent)) return
          const ahead = []
          let n = this.prev ? this.prev.nextSibling : this.parent.firstChild
          for (; n && n !== el; n = n.nextSibling) ahead.push(n)
          if (!n || !ahead.some((node) => node.nodeType === Node.ELEMENT_NODE)) return
          // Moving the others, not this row, keeps its focus and its running strike transition.
          const focused = document.activeElement
          el.after(...ahead)
          if (focused !== document.activeElement && focused && focused.isConnected) focused.focus({preventScroll: true})
        },
        // LiveView holds every patch until done(), so it runs whatever happens.
        async exit(done) {
          const el = this.el
          const timer = setTimeout(done, 1000)
          try {
            // On a live navigation LiveView removes every row, and the new main view is still detached.
            const main = this.liveSocket.main
            if (main && !main.el.isConnected) return
            this.restore()
            el.classList.add("setzkasten-struck")
            const line = el.querySelector(".setzkasten-strike")
            await settled(line ? line.getAnimations() : [])
            el.style.setProperty("--setzkasten-row-height", `${el.offsetHeight}px`)
            el.classList.add("setzkasten-row-collapse")
            await settled(el.getAnimations())
            if (el.contains(document.activeElement)) this.refocus()
            el.hidden = true
          } finally {
            clearTimeout(timer)
            done()
          }
        },
        // The next row, else the previous one, else the list or #main, as the modal's return.
        refocus() {
          const scope = this.el.closest("[data-focus-fallback]")
          const row = (scope && [...scope.children].find((child) => child.contains(this.el))) || this.el
          const siblings = (key) => {
            const list = []
            for (let n = row[key]; n; n = n[key]) list.push(n)
            return list
          }
          if ([...siblings("nextElementSibling"), ...siblings("previousElementSibling")].some(focusIn)) return
          const target = scope && visible(scope) ? scope : document.getElementById("main")
          if (!target) return
          if (!target.hasAttribute("tabindex")) target.setAttribute("tabindex", "-1")
          target.focus()
        }
      }
    </script>
    <li
      id={@id}
      class={[
        "list-row items-center",
        (@link? || @title_click) && !@selected &&
          [
            if(@details?,
              do: "md:hover:not-has-[.setzkasten-row-details:hover]:bg-base-200",
              else: "md:hover:bg-base-200"
            ),
            "has-[.list-col-grow>:is(a,button):active]:bg-base-200"
          ],
        @selected && "setzkasten-row-selected",
        @lead_from == :sm && "max-sm:[--list-grid-cols:1fr]",
        @lead_from == :md && "max-md:[--list-grid-cols:1fr]",
        @wrap? && "max-md:gap-y-1",
        @class
      ]}
      phx-target={!@on_click && assigns[:"phx-target"]}
      phx-hook={@exit == :strike && "Setzkasten.Components.Data.RowExit"}
      phx-remove={@exit == :strike && row_exit()}
      {@rest}
    >
      <div
        :if={@leading != [] or @check?}
        class={[
          "flex items-center",
          @check? && "gap-3",
          @wrap? && "max-md:row-[1/span_2] max-md:self-start",
          @muted && !@check? && "opacity-70",
          from_classes(@lead_from)
        ]}
      >
        <label
          :if={@check?}
          class={[
            "relative z-10 flex after:absolute after:left-1/2 after:top-1/2 after:size-8",
            "after:-translate-x-1/2 after:-translate-y-1/2 pointer-coarse:after:size-11",
            from_classes(@check_from)
          ]}
        >
          <input
            type="checkbox"
            id={@id && "#{@id}-check"}
            class="checkbox checkbox-sm"
            checked={@checked}
            aria-label={@check_label}
            phx-click={@check_js}
          />
        </label>
        <div :if={@check? and @leading != []} class={["flex items-center", @muted && "opacity-70"]}>
          {render_slot(@leading)}
        </div>
        <%= if !@check? do %>
          {render_slot(@leading)}
        <% end %>
      </div>
      <div class="list-col-grow min-w-0">
        <%!-- Floats at the end of the title line; the meta line (truncate makes it a block
             formatting context) takes the full width below it, or sits beside a second line. --%>
        <div
          :if={@title_trailing?}
          class={[
            "float-end ms-3 flex flex-col items-end text-end tabular-nums md:hidden",
            @muted && "text-base-content/70"
          ]}
        >
          {render_slot(@trailing, :title)}
        </div>
        <.link
          :if={@link?}
          navigate={@navigate}
          patch={@patch}
          href={@href}
          class={[@title_class, "wrap-anywhere", stretched()]}
          aria-current={@selected && "true"}
          autofocus={@autofocus}
        >
          <.row_title strike={@exit == :strike}>
            <.row_name title={@title} />{render_slot(@inner_block)}
          </.row_title>
        </.link>
        <button
          :if={!@link? && @title_click}
          type="button"
          class={["block cursor-pointer text-start wrap-anywhere", @title_class, stretched()]}
          aria-current={@selected && "true"}
          aria-expanded={@details? && to_string(@open)}
          aria-controls={@details_id}
          autofocus={@autofocus}
          phx-click={@title_click}
        >
          <.row_title strike={@exit == :strike}>
            <.row_name title={@title} />{render_slot(@inner_block)}
          </.row_title>
        </button>
        <p
          :if={!@link? && !@title_click}
          class={[@title_class, "wrap-anywhere"]}
          aria-current={@selected && "true"}
        >
          <.row_title strike={@exit == :strike}>
            <.row_name title={@title} />{render_slot(@inner_block)}
          </.row_title>
        </p>
        <p :for={line <- @meta_lines} class="text-sm text-base-content/70 truncate">
          {render_slot(line)}
        </p>
        <div
          :if={@meta_trailing?}
          class="flex min-w-0 flex-wrap items-center gap-x-2 text-sm text-base-content/70"
        >
          <p :if={@meta != []} class="min-w-0 max-w-full truncate">
            {render_slot(List.last(@meta))}
          </p>
          <div class="flex shrink-0 items-center gap-2 md:hidden">
            {render_slot(@trailing, :meta)}
          </div>
        </div>
      </div>
      <div
        :for={trailing <- @trailing}
        class={[
          "flex flex-wrap items-center gap-2 md:justify-end md:text-end",
          if(@meta_trailing? or @title_trailing?,
            do: "max-md:hidden",
            else: [
              "max-md:row-start-2 max-md:min-w-0 max-md:[&_.text-end]:text-start",
              @grow_column
            ]
          ),
          @muted && "text-base-content/70",
          trailing[:class]
        ]}
      >
        {render_slot(trailing, :column)}
      </div>
      <div
        :if={@details?}
        class={[
          "setzkasten-row-chevron flex text-base-content/70",
          @wrap? && "max-md:row-[1/span_2]",
          @title_trailing? && "max-md:self-start max-md:translate-y-[calc(0.5lh-50%)]"
        ]}
        aria-hidden="true"
      >
        <.icon name="chevron-down" />
      </div>
      <div
        :if={@inline_actions != []}
        class={["relative z-10 hidden md:flex gap-1", @actions_class]}
      >
        <.icon_action
          :for={action <- @inline_actions}
          action={action}
          label={action_label(action, @title)}
          confirm_id={@confirm_id}
        />
      </div>
      <details
        :if={@action != []}
        class={
          [
            "dropdown dropdown-end relative z-10 open:z-20",
            @menu == :responsive && "md:hidden",
            @wrap? && "max-md:row-[1/span_2]",
            # Centred on the title line, beside the amount, at either button height.
            @title_trailing? && "max-md:self-start max-md:translate-y-[calc(0.5lh-50%)]"
          ]
        }
        phx-mounted={JS.ignore_attributes(["open"])}
        phx-click-away={JS.remove_attribute("open")}
        phx-window-keydown={JS.remove_attribute("open")}
        phx-key="Escape"
      >
        <summary
          id={@id && "#{@id}-menu-toggle"}
          class="btn btn-ghost btn-sm btn-square"
          aria-label={@menu_label}
          phx-keydown={close_menu({:closest, "details"})}
          phx-key="Escape"
        >
          <.icon name="ellipsis-vertical" />
        </summary>
        <ul class="menu dropdown-content bg-popover rounded-box border border-base-content/10 shadow-lg z-10 w-56">
          <li
            :for={action <- @action}
            class={[
              action[:disabled] && "menu-disabled",
              @menu == :always && action[:inline] && "md:hidden"
            ]}
          >
            <.link
              :if={action_link?(action)}
              navigate={action[:navigate]}
              patch={action[:patch]}
              href={action[:href]}
              method={action[:method]}
              id={action[:id] && "#{action[:id]}-menu-item"}
              class={action[:danger] && "text-error-ink"}
              phx-click={close_menu({:closest, "details"})}
              phx-keydown={close_menu({:closest, "details"})}
              phx-key="Escape"
            >
              <.icon :if={action[:icon]} name={action[:icon]} />{action.label}
            </.link>
            <button
              :if={!action_link?(action)}
              type="button"
              id={action[:id] && "#{action[:id]}-menu-item"}
              class={action[:danger] && "text-error-ink"}
              disabled={action[:disabled]}
              aria-haspopup={(action[:confirm] || action[:alert]) && "dialog"}
              phx-click={
                close_menu({:closest, "details"}) |> JS.concat(entry_click(action, @confirm_id))
              }
              phx-keydown={close_menu({:closest, "details"})}
              phx-key="Escape"
            >
              <.icon :if={action[:icon]} name={action[:icon]} />{action.label}
            </button>
          </li>
        </ul>
      </details>
      <div
        :if={@details?}
        id={@details_id}
        hidden={!@open}
        class={[
          "setzkasten-row-details relative z-10 row-start-2",
          @wrap? && "max-md:row-start-3",
          details_columns(assigns)
        ]}
      >
        {render_slot(@details)}
      </div>
    </li>
    """
  end

  attr :action, :map, required: true
  attr :label, :string, default: nil
  attr :confirm_id, :string, required: true

  defp icon_action(assigns) do
    assigns = assign(assigns, :label, assigns.label || assigns.action.label)

    ~H"""
    <.link
      :if={action_link?(@action)}
      navigate={@action[:navigate]}
      patch={@action[:patch]}
      href={@action[:href]}
      method={@action[:method]}
      id={@action[:id]}
      class="btn btn-ghost btn-sm btn-square"
      aria-label={@label}
    >
      <.icon name={@action[:icon] || "chevron-right"} />
    </.link>
    <button
      :if={!action_link?(@action)}
      type="button"
      id={@action[:id]}
      class="btn btn-ghost btn-sm btn-square"
      aria-label={@label}
      aria-haspopup={(@action[:confirm] || @action[:alert]) && "dialog"}
      disabled={@action[:disabled]}
      phx-click={entry_click(@action, @confirm_id)}
    >
      <.icon name={@action[:icon] || "chevron-right"} />
    </button>
    """
  end

  attr :strike, :boolean, required: true
  slot :inner_block, required: true

  defp row_title(%{strike: true} = assigns),
    do: ~H|<span class="setzkasten-strike">{render_slot(@inner_block)}</span>|

  defp row_title(assigns), do: ~H|{render_slot(@inner_block)}|

  attr :title, :string, required: true

  defp row_name(%{title: nil} = assigns), do: ~H""

  defp row_name(assigns),
    do: ~H|<span class="setzkasten-row-name" title={@title}>{@title}</span>|

  defp title_class(%{strong: true}), do: "font-semibold"
  defp title_class(%{muted: true}), do: "font-normal text-base-content/70"
  defp title_class(_assigns), do: "font-medium [.setzkasten-list-compact>li_&]:font-normal"

  defp title_click(assigns, link?) do
    click = if assigns.on_click && !link?, do: click_js(assigns.on_click, assigns[:"phx-target"])

    if assigns.exit == :strike and click,
      do: JS.dispatch("setzkasten:strike", to: {:closest, "li"}) |> JS.concat(click),
      else: click
  end

  defp row_exit, do: JS.dispatch("setzkasten:exit", blocking: true)

  defp toggle_details(id) do
    JS.toggle_attribute({"aria-expanded", "true", "false"})
    |> JS.toggle_attribute({"hidden", "hidden"}, to: "##{id}-details")
  end

  @details_start %{1 => "md:col-start-1", 2 => "md:col-start-2"}
  @details_end %{
    2 => "md:col-end-2",
    3 => "md:col-end-3",
    4 => "md:col-end-4",
    5 => "md:col-end-5",
    6 => "md:col-end-6",
    7 => "md:col-end-7"
  }

  # A row's details panel runs from the title's column to the end of the trailing columns (from
  # md, where those are columns of their own); below md the title's column alone, as the
  # trailing content sits in it or wraps under it. Columns past the explicit grid (trailing,
  # chevron, actions) are implicit, so the lines are counted, not taken from the end.
  defp details_columns(assigns) do
    title = if assigns.leading != [] or assigns.on_check != nil, do: 2, else: 1

    [
      Map.fetch!(@details_start, title),
      Map.fetch!(@details_end, title + 1 + length(assigns.trailing)),
      assigns.grow_column,
      "max-md:col-end-auto"
    ]
  end

  defp assign_check(%{on_check: nil} = assigns),
    do: assign(assigns, check?: false, check_js: nil, lead_from: nil)

  defp assign_check(assigns) do
    assign(assigns,
      check?: true,
      check_js: click_js(assigns.on_check, assigns[:"phx-target"]),
      check_label: assigns.check_label || "„#{assigns.title}“ auswählen",
      lead_from: if(assigns.leading == [], do: assigns.check_from)
    )
  end

  defp from_classes(nil), do: nil
  defp from_classes(:sm), do: "max-sm:hidden"
  defp from_classes(:md), do: "max-md:hidden"

  # The column a wrapped trailing line starts in: the title's, after a leading cell if one shows.
  defp grow_column(false, _leading, _assigns), do: "max-md:col-start-1"
  defp grow_column(true, [_ | _], _assigns), do: "max-md:col-start-2"
  defp grow_column(true, [], %{check_from: :sm}), do: "max-sm:col-start-1 sm:max-md:col-start-2"
  defp grow_column(true, [], %{check_from: :md}), do: "max-md:col-start-1"
  defp grow_column(true, [], _assigns), do: "max-md:col-start-2"

  # With the trailing content at the end of the meta line, the last line renders beside it.
  defp meta_lines(%{trailing: [_ | _], trailing_on_phone: :meta, meta: meta}),
    do: Enum.drop(meta, -1)

  defp meta_lines(%{meta: meta}), do: meta

  # The row link (table) or the title link or button (list) covers the row; keyboard focus
  # rings the row, not the text.
  # outline-solid: the ::after inherits --tw-outline-style: none from outline-none.
  defp stretched do
    [
      "after:absolute after:inset-0 focus-visible:outline-none",
      "focus-visible:after:outline-2 focus-visible:after:outline-solid",
      "focus-visible:after:-outline-offset-2 focus-visible:after:outline-primary"
    ]
  end

  # As in Navigation: close the row menu and focus its summary (Escape binding on each item).
  defp close_menu(to), do: JS.remove_attribute("open", to: to) |> JS.focus_first(to: to)

  defp action_link?(action), do: Enum.any?([action[:navigate], action[:patch], action[:href]])

  defp plain_alert!(%{alert: alert, confirm: confirm})
       when is_binary(alert) and is_binary(confirm),
       do: raise(ArgumentError, "<.list_row> :action takes alert or confirm, not both")

  defp plain_alert!(%{alert: alert} = action) when is_binary(alert) do
    if action_link?(action),
      do:
        raise(
          ArgumentError,
          "<.list_row> :action with alert must be a button: a link acts without it"
        )
  end

  defp plain_alert!(_action), do: nil

  defp action_label(action, nil), do: action.label
  defp action_label(action, title), do: "#{action.label}: #{title}"

  @doc """
  Money in de-DE (`Setzkasten.Format.money/2`) inside `<data value>`, `tabular-nums`, no wrap.
  `tone` colours negative values `error-ink`, positive `success-ink`, zero 70 % (as shown, so
  a value that rounds to zero is zero). `tone={:negative}` colours only what needs attention:
  negative `error-ink`, zero 70 %, positive plain text, for balances in lists where green on
  every positive value would be noise. `decimals` (default 2; `0` for whole-currency KPIs)
  rounds half away from zero; `<data value>` keeps the exact value.
  `size={:lg}` for totals; inside `<.stat>` the stat sets the size. `currency_display={:code}`
  shows the ISO code instead of the symbol ("1,10 USD"), e.g. where several currencies meet.
  `minor_digits` says how many decimal places the integer's minor unit has: 2 by default, 0 for
  yen, 3 for dinar; `decimals` follows it unless given.

  A range in `decimals` shows the places a value has: `2..4` rounds to four and drops trailing
  zeros down to two (prices: 132,46 · 34,125 · 781,2345). `pad_decimals` keeps room for that
  many places (invisible tabular figures after the unit, left out of copying and screen
  readers), so mixed precisions line up on the comma in a right-aligned column without
  written zeros while the unit stays beside the number. The units must match for the commas
  to line up.

      <.amount value={@price} minor_digits={4} decimals={2..4} pad_decimals={4} />

  `placeholder` stands in for a nil `value`, e.g. `"–"` for a missing price: it takes the place
  of the last whole digit and keeps the room of the comma, the places and the unit invisibly,
  so it sits in the column's slot beside the comma.

      <.amount value={@price} placeholder="–" minor_digits={4} decimals={2..4} pad_decimals={4} />

      <.amount value={-7420} signed tone />
      <.amount value={@account.balance} tone={:negative} />
      <.amount value={6_327_914} decimals={0} />
      <.amount value={110} currency="USD" currency_display={:code} />
      <.amount value={4850} currency="JPY" minor_digits={0} currency_display={:code} />

  `animate` (needs an `id`): when a LiveView update changes the value, it counts from the old to
  the new value. Never on first render. Inside a `<.stat>` value the stat does this already.

      <.amount id="balance" value={@balance} signed tone animate />
  """
  attr :value, :any, required: true, doc: "integer minor units (cents) or Decimal"
  attr :currency, :string, default: "EUR"
  attr :currency_display, :atom, default: :symbol, values: [:symbol, :code]
  attr :minor_digits, :integer, default: 2, doc: "decimal places of the integer's minor unit"

  attr :decimals, :any,
    default: nil,
    doc: "shown decimal places, or a range `2..4`; `minor_digits` by default"

  attr :pad_decimals, :integer,
    default: nil,
    doc: "room for this many decimal places, so a column aligns on the comma"

  attr :placeholder, :string, default: nil, doc: "shown in the number's slot when `value` is nil"

  attr :signed, :boolean, default: false

  attr :tone, :any,
    default: false,
    values: [false, true, :negative],
    doc: "`true`: by sign; `:negative`: only negative and zero"

  attr :size, :atom, default: :inherit, values: [:inherit, :lg]
  attr :animate, :boolean, default: false, doc: "count on change; needs `id`"
  attr :class, :any, default: nil
  attr :rest, :global

  def amount(%{animate: true, rest: rest}) when not is_map_key(rest, :id) do
    raise ArgumentError, "<.amount animate> needs an id: LiveView hooks run on elements with one"
  end

  def amount(%{value: nil, placeholder: placeholder} = assigns) when is_binary(placeholder) do
    decimals = assigns.decimals || assigns.minor_digits
    places = max(assigns.pad_decimals || 0, most_places(decimals))

    {_number, unit} =
      0
      |> Format.money(
        currency: assigns.currency,
        currency_display: assigns.currency_display,
        minor_digits: assigns.minor_digits,
        decimals: 0
      )
      |> String.split("\u00A0", parts: 2)
      |> List.to_tuple()

    fraction = if places > 0, do: "," <> String.duplicate("0", places), else: ""
    assigns = assign(assigns, :slot, fraction <> "\u00A0" <> unit)

    ~H"""
    <span
      class={["tabular-nums whitespace-nowrap", @size == :lg && "text-lg font-semibold", @class]}
      {@rest}
    >{@placeholder}<span class="invisible select-none" aria-hidden="true">{@slot}</span></span>
    """
  end

  def amount(assigns) do
    decimals = assigns.decimals || assigns.minor_digits

    {number, unit} =
      assigns.value
      |> Format.money(
        currency: assigns.currency,
        currency_display: assigns.currency_display,
        signed: assigns.signed,
        minor_digits: assigns.minor_digits,
        decimals: decimals
      )
      |> String.split("\u00A0", parts: 2)
      |> List.to_tuple()

    assigns =
      assign(assigns,
        decimals: decimals,
        number: number,
        unit: unit,
        pad: decimal_pad(number, assigns.pad_decimals),
        machine_places: max(assigns.minor_digits, most_places(decimals))
      )

    ~H"""
    <data
      value={Format.machine(@value, minor_digits: @minor_digits, decimals: @machine_places)}
      phx-hook={@animate && "Setzkasten.Components.Data.LiveValue"}
      class={[
        "tabular-nums whitespace-nowrap",
        @tone && tone_class(Format.shown_sign(@value, @decimals, @minor_digits), @tone),
        @size == :lg && "text-lg font-semibold",
        @class
      ]}
      {@rest}
    >{@number <> "\u00A0" <> @unit}<span :if={@pad} class="invisible select-none" aria-hidden="true">{@pad}</span></data>
    """
  end

  # Invisible tabular zeros, not U+2007: Figtree's figure space is wider than its tabular figures.
  defp decimal_pad(_number, nil), do: nil

  defp decimal_pad(number, places) do
    shown = number |> String.split(",") |> Enum.at(1, "") |> String.length()

    case places - shown do
      missing when missing <= 0 -> nil
      missing when shown == 0 -> "," <> String.duplicate("0", missing)
      missing -> String.duplicate("0", missing)
    end
  end

  defp most_places(_first..last//_), do: last
  defp most_places(places), do: places

  defp tone_class(-1, _tone), do: "text-error-ink"
  defp tone_class(1, true), do: "text-success-ink"
  defp tone_class(1, :negative), do: nil
  defp tone_class(0, _tone), do: "text-base-content/70"

  @doc """
  A code such as an ISIN, WKN, IBAN or ticker symbol, in running text, a meta line or
  `cell_sub`: the theme's monospace stack (`font-mono`), so 0 and O, 1, I and l differ, with a
  slashed zero where the font has one, scaled to the text's cap height. Browsers leave it
  untranslated. The class `setzkasten-identifier` does the same on any element;
  `<.input identifier>` is the field for one.

      <.cell_sub><.identifier>{s.isin}</.identifier><.meta_sep /><.identifier>{s.symbol}</.identifier></.cell_sub>
  """
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def identifier(assigns) do
    ~H"""
    <span class={["setzkasten-identifier", @class]} translate="no" {@rest}>{render_slot(@inner_block)}</span>
    """
  end

  @doc """
  A KPI tile: daisyUI `stat` on base-100 with a hairline and `tabular-nums`.
  `size={:sm}` (`text-2xl`) for tile grids where 32px overflows, `size={:lg}` for a hero figure
  (32px on phones, 40px from `sm`). `tone` (`:success`,
  `:warning`, `:error`) colours the value with the ink tokens. `stale` adds a badge instead of fading the value;
  `loading` shows a skeleton in place of the value. The inner block replaces `value`.
  `desc` is a plain line under the value; the `:note` slot takes its place for markup (a
  toned delta, a date with a name) in the same small text.

  `:meter` holds a full-width meter under the value, before the note (a battery level as
  `<.bar label="Ladestand" value={82} hide_label />`): a block of its own, where a note is a
  line of inline text.

  `:figure` is a non-interactive widget at the end of the tile (daisyUI `stat-figure`): a
  plush, an icon, a gauge or a sparkline, centred beside the rows. Below `sm` it moves to the
  end of the label row and value and note take the full width, so a narrow tile keeps room for
  the number. It is hidden from screen readers; give it `label` when it says something the
  value does not (a gauge's verdict), and it becomes an image with that name.

  `navigate`, `patch` or `href` makes the tile a link to the KPI's detail page: the label is the
  link and covers the tile, `:meter` and `:figure` included, which takes a light fill under the
  pointer and on tap; keyboard focus rings the tile.

  With an `id`, a value that a LiveView update changes counts from the old to the new number
  (500 ms, `tabular-nums`); never on first render or a reconnect that brings the same value.
  Numbers in the components' German format ("2,14", "−0,88", "12.521,00 €"); the final text is
  the server's. `animate={false}` for values that change every second. Reduced motion: the new
  value stands at once.

  `setzkasten-stat-grid` on a grid of stats lets the tiles share its rows (subgrid, two rows a
  tile, three once one has a note), so a label on two lines keeps every value of the row level.
  Opt-in, as each tile then spans rows of the grid: leave it off where a stat places itself
  (`row-span-2`) or the grid sizes its rows (`auto-rows-fr`).

  `setzkasten-stat-strip` on a plain `<div>` lays its stats out as one flat strip instead of
  tiles, e.g. the key figures at the top of a page: no tile border, fill or rounding, a hairline
  above and below the strip and between the stats, the first stat's label flush with the page.
  It sets its own columns (leave out `grid`, `grid-cols-*` and `gap-*`): one row from `md`, a
  column per stat; below `md` two columns, with a hairline between the rows and the first stat
  of each row flush. The stats share the strip's rows as in `setzkasten-stat-grid` (no need to
  add it), and values of different sizes sit on one baseline. `size={:lg}` makes one or two of
  them the strip's hero (40px from `sm`, 32px on phones), the others stay `:md` or `:sm`.
  `:note`, `:meter`, `:figure`, links and the change animation work as in a tile.

      <div class="setzkasten-stat-strip">
        <.stat id="net" label="Netto" value="1.234,56" unit="€" size={:lg} />
        <.stat id="gross" label="Brutto" value="1.612,40" unit="€" size={:sm} />
        <.stat id="tax" label="Steuern" value="377,84" unit="€" size={:sm}>
          <:note>23,4 % vom Brutto</:note>
        </.stat>
      </div>

      <div class="setzkasten-stat-grid grid grid-cols-2 md:grid-cols-4 gap-4">
        <.stat label="PV jetzt" value="1.234" unit="W" desc="Akku 82 %" size={:sm} />
        <.stat label="Depot" value="63.279" unit="€">
          <:note><.amount value={50_000} signed tone /> heute</:note>
        </.stat>
        <.stat label="PV jetzt" value="486" unit="W" size={:sm}>
          <:figure><.plush name="sunny" size={:lg} /></:figure>
        </.stat>
        <.stat label="Dein Saldo" value="12,50" unit="€" navigate={~p"/salden"} />
      </div>
  """
  attr :id, :string, default: nil, doc: "needed for the change animation"
  attr :label, :string, required: true
  attr :value, :any, default: nil
  attr :unit, :string, default: nil
  attr :desc, :string, default: nil
  attr :tone, :atom, default: nil, values: [nil, :success, :warning, :error]
  attr :size, :atom, default: :md, values: [:md, :sm, :lg]
  attr :stale, :boolean, default: false
  attr :stale_label, :string, default: "veraltet"
  attr :loading, :boolean, default: false
  attr :animate, :boolean, default: true, doc: "count on change (with `id`)"
  attr :navigate, :string, default: nil, doc: "makes the tile a link (also `patch`, `href`)"
  attr :patch, :string, default: nil
  attr :href, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block
  slot :note, doc: "markup in place of `desc` (the slot wins)"

  slot :meter, doc: "a full-width meter under the value, e.g. `<.bar hide_label>`"

  slot :figure, doc: "a widget at the end of the tile: plush, icon, gauge, sparkline" do
    attr :label, :string, doc: "makes the figure an image with this name; hidden without"
  end

  def stat(assigns) do
    assigns =
      assign(assigns,
        live: assigns.id && assigns.animate,
        link?: Enum.any?([assigns.navigate, assigns.patch, assigns.href])
      )

    ~H"""
    <div
      id={@id}
      class={[
        "stat bg-base-100 rounded-box border border-base-content/10",
        @link? &&
          [
            "relative hover:bg-base-200 has-[a:active]:bg-base-200",
            "has-[a:focus-visible]:outline-2 has-[a:focus-visible]:outline-primary",
            "has-[a:focus-visible]:outline-offset-2"
          ],
        @class
      ]}
      aria-busy={@loading && "true"}
      {@rest}
    >
      <div class="stat-title">
        <.link
          :if={@link?}
          navigate={@navigate}
          patch={@patch}
          href={@href}
          class="after:absolute after:inset-0 after:z-1 after:rounded-box focus-visible:outline-none"
        >
          {@label}
        </.link>
        {if !@link?, do: @label}
      </div>
      <div
        :if={@loading}
        class={["skeleton h-8 w-full max-w-24 mt-1", @figure != [] && "max-sm:col-span-2"]}
      >
      </div>
      <div
        :if={!@loading}
        id={@live && "#{@id}-value"}
        phx-hook={@live && "Setzkasten.Components.Data.LiveValue"}
        class={[
          "stat-value tabular-nums",
          @figure != [] && "max-sm:col-span-2",
          @size == :sm && "text-2xl",
          @size == :lg && "text-[2rem] sm:text-[2.5rem]",
          @tone == :success && "text-success-ink",
          @tone == :warning && "text-warning-ink",
          @tone == :error && "text-error-ink"
        ]}
      >
        <span :if={@value}>{@value}</span>{render_slot(@inner_block)}
        <span :if={@unit} class="text-base font-semibold text-base-content/70">{@unit}</span>
      </div>
      <div
        :if={@meter != [] || @desc || @note != [] || @stale}
        class={[
          "stat-desc whitespace-normal",
          if(@meter != [],
            do: "mt-1 flex flex-col gap-1.5",
            else: "flex flex-wrap items-center gap-1"
          ),
          @figure != [] && "max-sm:col-span-2"
        ]}
      >
        <div :if={@meter != []}>{render_slot(@meter)}</div>
        <%= if @meter != [] do %>
          <div :if={@desc || @note != [] || @stale} class="flex flex-wrap items-center gap-1">
            {stat_note(assigns)}
          </div>
        <% else %>
          {stat_note(assigns)}
        <% end %>
      </div>
      <div
        :for={figure <- @figure}
        class="stat-figure w-max max-sm:[grid-row:1] max-sm:self-start"
        role={figure[:label] && "img"}
        aria-label={figure[:label]}
        aria-hidden={!figure[:label] && "true"}
      >
        {render_slot(figure)}
      </div>
    </div>
    <script :type={ColocatedHook} name=".LiveValue">
      const NUMBER = /^(.*?)([+\u2212-]?)(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d+))?(\D*)$/s
      const parse = (text) => {
        const m = NUMBER.exec(text)
        if (!m) return null
        const [, prefix, sign, int, frac = "", suffix] = m
        const units = Number(int.replace(/\./g, "") + frac)
        return {
          prefix, suffix, d: frac.length,
          units: sign && sign !== "+" ? -units : units,
          plus: sign === "+",
          minus: sign && sign !== "+" ? sign : null,
          ungrouped: !int.includes(".") && int.length > 3
        }
      }
      // Mirrors Setzkasten.Format: thousands dot, decimal comma, no sign on zero.
      const format = (units, t) => {
        const digits = String(Math.abs(units)).padStart(t.d + 1, "0")
        let int = t.d ? digits.slice(0, -t.d) : digits
        if (t.grouped) int = int.replace(/\B(?=(\d{3})+$)/g, ".")
        const sign = units === 0 ? "" : units < 0 ? t.minus : t.plus ? "+" : ""
        return t.prefix + sign + int + (t.d ? "," + digits.slice(-t.d) : "") + t.suffix
      }
      const reduced = () => matchMedia("(prefers-reduced-motion: reduce)").matches
      const ms = (css, name, fallback) => {
        const v = css.getPropertyValue(name).trim()
        return v.endsWith("ms") ? parseFloat(v) : v.endsWith("s") ? parseFloat(v) * 1000 : fallback
      }
      export default {
        mounted() {
          this.node = this.find()
          this.text = this.node && this.node.data
        },
        updated() {
          const node = this.find()
          if (!node) return (this.node = this.text = null)
          const from = this.text && parse(this.shown ?? this.text)
          const to = parse(node.data)
          const changed = node.data !== this.text
          this.node = node
          this.text = node.data
          if (!changed || !from || !to || from.prefix !== to.prefix || from.suffix !== to.suffix) return
          const scale = 10 ** (to.d - from.d)
          const start = Math.round(from.units * scale)
          if (start === to.units) return
          if (!reduced()) this.roll(start, to, {
            ...to,
            plus: to.plus || from.plus,
            minus: to.minus || from.minus || "\u2212",
            grouped: !(to.ungrouped || from.ungrouped)
          })
        },
        destroyed() { this.stop() },
        find() {
          const walker = document.createTreeWalker(this.el, NodeFilter.SHOW_TEXT, {
            acceptNode: (n) =>
              n.parentElement.closest("[phx-hook]") !== this.el ? NodeFilter.FILTER_REJECT
                : /\d/.test(n.data) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP
          })
          return walker.nextNode()
        },
        roll(start, to, t) {
          this.stop()
          const css = getComputedStyle(this.el)
          const duration = ms(css, "--setzkasten-duration-count", 500)
          const easing = css.getPropertyValue("--setzkasten-ease-out").trim() || "ease-out"
          // An empty animation carries the eased progress of the motion token.
          const anim = this.el.animate([], { duration, easing })
          this.anim = anim
          const step = () => {
            const p = anim.effect.getComputedTiming().progress
            if (anim !== this.anim) return
            if (p === null || anim.playState === "finished") return this.stop()
            this.shown = format(Math.round(start + (to.units - start) * p), t)
            if (this.node.data !== this.shown) this.node.data = this.shown
            this.frame = requestAnimationFrame(step)
          }
          step()
        },
        stop() {
          cancelAnimationFrame(this.frame)
          if (this.anim) this.anim.cancel()
          this.anim = null
          this.shown = null
          if (this.node && this.text != null && this.node.data !== this.text) this.node.data = this.text
        }
      }
    </script>
    """
  end

  @doc """
  Label → value facts in 14px, as tables. Values right-aligned with tabular figures.

  For a calculation, mark items `strong` (label and value semibold, e.g. the start value) and
  the result `total` (strong, with a stronger hairline above it, `base-content/30`). As soon as
  one item is marked, the other values drop to regular weight, so the marked ones stand out.

      <.description_list>
        <:item label="TER">0,22 %</:item>
      </.description_list>

      <.description_list>
        <:item label="Anfangswert" strong>10.000,00 €</:item>
        <:item label="Einzahlungen">+500,00 €</:item>
        <:item label="Endwert" total>10.812,00 €</:item>
      </.description_list>
  """
  attr :class, :any, default: nil
  attr :rest, :global

  slot :item, required: true do
    attr :label, :string, required: true
    attr :strong, :boolean
    attr :total, :boolean
  end

  def description_list(assigns) do
    assigns = assign(assigns, :marked?, Enum.any?(assigns.item, &(&1[:strong] || &1[:total])))

    ~H"""
    <dl class={["text-sm", @class]} {@rest}>
      <div
        :for={item <- @item}
        class={[
          "flex justify-between gap-4 py-2 border-b border-base-content/10",
          item[:total] && "border-t border-t-base-content/30 -mt-px",
          (item[:strong] || item[:total]) && "font-semibold"
        ]}
      >
        <dt class={!(item[:strong] || item[:total]) && "text-base-content/70"}>{item.label}</dt>
        <dd class={[
          "min-w-0 text-end tabular-nums wrap-anywhere",
          !@marked? && "font-medium"
        ]}>
          {render_slot(item)}
        </dd>
      </div>
    </dl>
    """
  end

  @bar_tones %{
    primary: "progress-primary",
    info: "progress-info",
    success: "progress-success",
    warning: "progress-warning",
    error: "progress-error",
    neutral: "setzkasten-progress-neutral"
  }

  @bar_colors %{
    1 => "text-chart-1-fill",
    2 => "text-chart-2-fill",
    3 => "text-chart-3-fill",
    4 => "text-chart-4-fill",
    5 => "text-chart-5-fill",
    6 => "text-chart-6-fill",
    7 => "text-chart-7-fill",
    8 => "text-chart-8-fill",
    {:seq, 1} => "text-seq-1",
    {:seq, 2} => "text-seq-2",
    {:seq, 3} => "text-seq-3",
    {:seq, 4} => "text-seq-4",
    {:seq, 5} => "text-seq-5",
    other: "text-chart-other-fill"
  }

  @doc """
  A share or fill level as native `<progress>` with label and value. The pastel tones
  (`:info`, `:success`, `:warning`, `:error`) are below 3:1 against their track in the light
  theme; use them with `show_value`. `:neutral` is base-content 70 %, a quiet bar for a share
  that is no state; it keeps 3:1 against its track and can stand alone. `target` draws a 2px
  marker at its exact share as SVG geometry (no inline style, so it works under a strict CSP).

  `hide_label` drops the visible label (it stays the progress's accessible name), for a bar
  whose label is said next to it, as a stat's `:meter` under its value.

  `color` (a chart series 1–8, `:other` or a sequential step `{:seq, 1..5}`) draws the bar in
  that series' `chart-N-fill`, without an outline, in place of `tone`, so a bar beside a chart
  keeps its series' colour without borrowing a tone's meaning. Series 1, 4, 5 and 8 keep 3:1
  against their track and stand alone; series 2, 3, 6, 7, `:other` and the sequential steps
  1–3 need `show_value` or their value as text beside them (a stat's `:meter`).

      <.bar label="Aktien weltweit" value={72} target={70} show_value />
      <.bar label="Solar" value={64} color={2} show_value />
  """
  attr :label, :string, required: true
  attr :value, :any, required: true
  attr :max, :any, default: 100
  attr :tone, :atom, default: :primary, values: Map.keys(@bar_tones)

  attr :color, :any,
    default: nil,
    values: [nil | Map.keys(@bar_colors)],
    doc: "a chart series 1–8, `:other` or `{:seq, 1..5}`, in place of `tone`"

  attr :show_value, :boolean, default: false
  attr :hide_label, :boolean, default: false, doc: "no visible label; it stays the bar's name"
  attr :value_label, :string, default: nil, doc: "replaces the computed percentage"
  attr :target, :any, default: nil
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, doc: "a line below the bar (e.g. the target)"

  def bar(assigns) do
    assigns =
      assign(assigns,
        tone_class:
          if(assigns.color,
            do: @bar_colors[assigns.color],
            else: @bar_tones[assigns.tone]
          ),
        percent: percent(assigns.value, assigns.max),
        target_x: assigns.target && target_x(assigns.target, assigns.max)
      )

    ~H"""
    <div class={@class} {@rest}>
      <div :if={!@hide_label or @show_value} class="flex justify-between gap-4 text-sm">
        <span :if={!@hide_label}>{@label}</span>
        <span :if={@show_value} class="ms-auto tabular-nums">
          {@value_label || Format.number(@percent) <> " %"}
        </span>
      </div>
      <div class="relative flex">
        <progress
          class={["progress w-full", @tone_class]}
          value={min(@value, @max)}
          max={@max}
          aria-label={@label}
        ></progress>
        <svg
          :if={@target_x}
          class="absolute -top-0.5 left-0 h-3 w-full overflow-visible pointer-events-none"
          aria-hidden="true"
        >
          <rect
            x={@target_x}
            width="2"
            height="100%"
            transform="translate(-1 0)"
            class="fill-base-content"
          />
        </svg>
      </div>
      <p :if={@inner_block != []} class="text-xs text-base-content/70">{render_slot(@inner_block)}</p>
    </div>
    """
  end

  defp percent(_value, max) when max == 0, do: 0
  defp percent(value, max), do: round(value / max * 100)

  # The marker's x as an SVG percentage, exact to 0.001 % ("12.5%", "70%").
  defp target_x(_target, max) when max == 0, do: "0%"

  defp target_x(target, max),
    do: (target / max * 100) |> max(0.0) |> min(100.0) |> svg_percent()

  defp stat_note(assigns) do
    ~H"""
    <span :if={@stale} class="badge badge-sm">
      <span class="status status-warning" aria-hidden="true"></span>{@stale_label}
    </span>
    <span :if={@note != []}>{render_slot(@note)}</span>
    {if @note == [], do: @desc}
    """
  end

  defp svg_percent(share) do
    share = Float.round(share * 1.0, 3)
    whole = trunc(share)
    if share == whole, do: "#{whole}%", else: "#{share}%"
  end

  @share_fills %{
    1 => "fill-chart-1-fill",
    2 => "fill-chart-2-fill",
    3 => "fill-chart-3-fill",
    4 => "fill-chart-4-fill",
    5 => "fill-chart-5-fill",
    6 => "fill-chart-6-fill",
    7 => "fill-chart-7-fill",
    8 => "fill-chart-8-fill",
    {:seq, 1} => "fill-seq-1",
    {:seq, 2} => "fill-seq-2",
    {:seq, 3} => "fill-seq-3",
    {:seq, 4} => "fill-seq-4",
    {:seq, 5} => "fill-seq-5",
    other: "fill-chart-other-fill",
    success: "fill-success-ink",
    error: "fill-error-ink",
    primary: "fill-primary",
    neutral: "fill-base-content/70"
  }

  @share_heights %{sm: "h-2", md: "h-3"}
  @share_track "fill-base-content/10"

  @doc """
  A whole split into its shares in one continuous bar: the power of each plug, a portfolio by
  asset class, spending by category. The segments sit flush in one rounded track, as wide as
  their values, in the given order (put the largest first and a grouped rest last), with a 2px
  gap between neighbours that shows the surface, so similar fills stay apart; no outlines.

  `segments` are maps with `label`, `value` (a number), `color` (a chart series 1–8,
  `:other` for the grouped rest, `{:seq, 1..5}` for ordered bins such as particle sizes, or
  `:success`, `:error`, `:primary`, `:neutral`, as in `legend`) and an optional `value_label` ("412 W"; without it the share in percent). `max`
  larger than the sum leaves the rest as empty track; by default the bar is full. A negative
  value counts as 0, and a whole of 0 shows the empty track.

  The values are text: a `legend` with a value per segment under the bar (two columns on
  phones), or with `legend={false}` a list for screen readers only; the bar itself is hidden
  from them. The group is named by `label`, with the whole's `value_label` at its end. Widths
  are SVG geometry, no inline style, and do not animate. A segment narrower than the gap
  vanishes from the bar and stays in the legend. `id` defaults to one derived from `label`
  (pass `id` when two share bars share a label on one page).

      <.share_bar
        label="Steckdosen"
        value_label="756 W"
        segments={[
          %{label: "Waschmaschine", value: 412, color: 1, value_label: "412 W"},
          %{label: "Arbeitsplatz", value: 138, color: 2, value_label: "138 W"},
          %{label: "Sonstige", value: 28, color: :other, value_label: "28 W"}
        ]}
      />
  """
  attr :id, :string, default: nil, doc: "needed when two share bars share a label on one page"
  attr :label, :string, required: true
  attr :value_label, :string, default: nil, doc: "the whole, at the end of the label row"

  attr :segments, :list,
    required: true,
    doc: "maps with `label`, `value`, `color` and an optional `value_label`"

  attr :max, :any, default: nil, doc: "the whole when larger than the sum of the values"
  attr :size, :atom, default: :md, values: [:sm, :md]
  attr :legend, :boolean, default: true, doc: "`false`: the values for screen readers only"
  attr :class, :any, default: nil
  attr :rest, :global

  def share_bar(assigns) do
    total = assigns.segments |> Enum.map(&share_value/1) |> Enum.sum()
    whole = max(total, assigns.max || 0)

    assigns =
      assign(assigns,
        id: assigns.id || "share-bar-#{:erlang.phash2(assigns.label)}",
        height_class: @share_heights[assigns.size],
        parts: share_parts(assigns.segments, total, whole),
        items: Enum.map(assigns.segments, &share_item(&1, whole))
      )

    ~H"""
    <div
      id={@id}
      role="group"
      aria-labelledby={"#{@id}-label"}
      class={["flex flex-col gap-1.5", @class]}
      {@rest}
    >
      <div class="flex justify-between gap-4 text-sm">
        <span id={"#{@id}-label"}>{@label}</span>
        <span :if={@value_label} class="tabular-nums">{@value_label}</span>
      </div>
      <div class={["overflow-hidden rounded-box", @height_class]} aria-hidden="true">
        <svg class="block h-full w-full">
          <svg :for={part <- @parts} x={part.x} width={part.width} overflow="hidden">
            <rect x={part.inset} width="100%" height="100%" class={part.fill} />
          </svg>
        </svg>
      </div>
      <.legend :if={@legend} items={@items} class="mt-0.5" />
      <ul :if={!@legend} class="sr-only">
        <li :for={item <- @items}>{item.label}: {item.value_label}</li>
      </ul>
    </div>
    """
  end

  # Nested viewports in percent, each rect inset by the gap, so nothing measures in pixels.
  defp share_parts(_segments, _total, whole) when whole <= 0,
    do: [%{x: "0%", width: "100%", inset: "0", fill: @share_track}]

  defp share_parts(segments, total, whole) do
    spans =
      segments
      |> Enum.scan({0, 0, nil}, fn segment, {_start, stop, _fill} ->
        {stop, stop + share_value(segment), Map.fetch!(@share_fills, segment.color)}
      end)
      |> Kernel.++([{total, whole, @share_track}])
      |> Enum.reject(fn {start, stop, _fill} -> stop <= start end)

    spans
    |> Enum.with_index()
    |> Enum.map(fn {{start, stop, fill}, index} ->
      x = start / whole * 100

      %{
        x: svg_percent(x),
        width: svg_percent(stop / whole * 100 - x),
        inset: if(index == 0, do: "0", else: "2"),
        fill: fill
      }
    end)
  end

  defp share_item(segment, whole) do
    %{
      label: segment.label,
      color: segment.color,
      value_label: segment[:value_label] || share_percent(share_value(segment), whole)
    }
  end

  defp share_value(segment), do: max(segment.value, 0)

  defp share_percent(_value, whole) when whole <= 0, do: "0 %"
  defp share_percent(value, whole), do: Format.number(round(value / whole * 100)) <> " %"

  @avatar_tones %{
    primary: "bg-primary text-primary-content",
    neutral: "bg-neutral text-neutral-content",
    secondary: "bg-secondary text-secondary-content",
    accent: "bg-accent text-accent-content",
    info: "bg-info text-info-content",
    success: "bg-success text-success-content",
    warning: "bg-warning text-warning-content",
    error: "bg-error text-error-content",
    base: "bg-base-300 text-base-content"
  }

  @avatar_sizes %{
    sm: {"w-8", "text-xs", "size-4"},
    md: {"w-10", "text-sm", "size-5"},
    lg: {"w-12", "text-base", "size-6"}
  }

  @doc """
  Initials or an icon on a quiet base-300 tile, or on a theme fill with `tone` (every
  fill/content pair ≥ 4.5:1; `:primary` e.g. for the signed-in user). Square chip
  (`rounded-field`) by default, `shape={:round}` for people. Hidden from screen readers unless
  `label` is set (the name usually sits next to it). `loading` shows a spinner in the tile
  instead of its content (same size and tone); with reduced motion a still ellipsis. Only an
  avatar with `label` announces it (`aria-busy`); a hidden one leaves that to its row.

      <.avatar initials="KD" size={:sm} />
      <.avatar icon="user" shape={:round} />
      <.avatar initials="JM" tone={:primary} />
      <.avatar initials="DB" loading />
  """
  attr :initials, :string, default: nil
  attr :icon, :string, default: nil
  attr :tone, :atom, default: :base, values: Map.keys(@avatar_tones)
  attr :size, :atom, default: :md, values: [:sm, :md, :lg]
  attr :shape, :atom, default: :square, values: [:square, :round]
  attr :label, :string, default: nil
  attr :loading, :boolean, default: false
  attr :class, :any, default: nil

  def avatar(assigns) do
    {width, text, icon_size} = Map.fetch!(@avatar_sizes, assigns.size)

    assigns =
      assign(assigns,
        tone_class: @avatar_tones[assigns.tone],
        width: width,
        text: text,
        icon_size: icon_size
      )

    ~H"""
    <div
      class={["avatar avatar-placeholder", @class]}
      aria-hidden={if(@label, do: nil, else: "true")}
      role={@label && "img"}
      aria-label={@label}
      aria-busy={@label && @loading && "true"}
    >
      <div class={[
        @tone_class,
        @width,
        if(@shape == :round, do: "rounded-full", else: "rounded-field")
      ]}>
        <span :if={@loading} class={["loading loading-spinner motion-reduce:hidden", @icon_size]}></span>
        <.icon :if={@loading} name="ellipsis" class={[@icon_size, "motion-safe:hidden"]} />
        <span :if={@initials && !@loading} class={@text}>{@initials}</span>
        <.icon :if={@icon && !@initials && !@loading} name={@icon} class={@icon_size} />
      </div>
    </div>
    """
  end

  @chart_heights %{sm: "h-56", md: "h-64", lg: "h-76", auto: nil}

  @doc """
  The frame around an app-drawn chart (Chart.js etc.): card with title and `:actions`,
  `role="img"` with `summary` as its name, a `phx-hook` container with `phx-update="ignore"`
  and a `<canvas>`, an optional `:legend`, and `:data` folded into "Werte als Tabelle" (the
  keyboard and touch path to exact values). `loading` shows a skeleton. Without `hook` the
  inner block is drawn instead of the canvas (static SVG charts).

  The hook element is `relative` and holds only the canvas, as Chart.js's responsive mode
  needs; the card is `min-w-0`, so in a flex row it shrinks below the canvas's last width and
  the chart can follow.

  `hook_attrs` go on the hook element (`<id>-chart`), e.g. the series as `data-*`: after
  mount LiveView patches only the `data-*` of the ignored container and calls the hook's
  `updated()`. `id`, `class`, `phx-hook` and `phx-update` belong to the component. Global
  attrs stay on the card.

  `subtitle` carries the unit or period ("Leistung in Watt", "seit 27.08.2026 · 16 Tage"), so
  the ticks show bare numbers and need no axis title.

  `height` `:sm` 14rem, `:md` 16rem, `:lg` 19rem, or `:auto` for an inner block that sizes
  itself (an SVG at `width: 100%; height: auto`: heat strips, maps, small multiples); its
  `loading` skeleton takes the `:md` height. `:auto` with `hook` raises: a canvas has no
  height of its own to give.

      <.chart_card
        id="networth"
        title="Vermögen"
        hook="NetWorthChart"
        hook_attrs={%{"data-points" => Jason.encode!(@points)}}
        summary="…"
      >
        <:legend><.legend items={[%{label: "Vermögen", color: 1}]} /></:legend>
        <:data><.table id="networth-data" rows={@points} size={:sm} flush>…</.table></:data>
      </.chart_card>
  """
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :summary, :string, required: true
  attr :hook, :string, default: nil

  attr :hook_attrs, :map,
    default: %{},
    doc: "`data-*` on the hook element, e.g. the series; patched after mount"

  attr :height, :atom, default: :md, values: [:sm, :md, :lg, :auto]
  attr :level, :integer, default: 2
  attr :loading, :boolean, default: false
  attr :data_label, :string, default: "Werte als Tabelle"
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block
  slot :actions
  slot :legend
  slot :data

  def chart_card(%{height: :auto, hook: hook}) when is_binary(hook) do
    raise ArgumentError,
          "<.chart_card height={:auto}> needs an inner block, not a hook: a canvas takes its height from the card"
  end

  def chart_card(assigns) do
    height = @chart_heights[assigns.height]
    assigns = assign(assigns, height_class: height, skeleton_class: height || @chart_heights.md)

    ~H"""
    <section
      id={@id}
      class={[
        "setzkasten-chart-card card min-w-0 bg-base-100 border border-base-content/10",
        @class
      ]}
      aria-busy={@loading && "true"}
      {@rest}
    >
      <div class="card-body">
        <div class="flex flex-wrap items-start justify-between gap-2">
          <div class="min-w-0">
            <.dynamic_tag tag_name={"h#{@level}"} class="card-title">{@title}</.dynamic_tag>
            <p :if={@subtitle} class="text-sm text-base-content/70 max-w-prose wrap-anywhere">
              {@subtitle}
            </p>
          </div>
          <div :if={@actions != []} class="flex flex-wrap items-center gap-2">
            {render_slot(@actions)}
          </div>
        </div>
        <div :if={@loading} class={@skeleton_class}>
          <div class="skeleton h-full"></div>
        </div>
        <div :if={!@loading} role="img" aria-label={@summary} class={["flex flex-col", @height_class]}>
          {if !@hook, do: render_slot(@inner_block)}
          <div
            :if={@hook}
            id={"#{@id}-chart"}
            phx-hook={@hook}
            phx-update="ignore"
            class="relative h-full"
            {@hook_attrs}
          >
            <canvas></canvas>
          </div>
        </div>
        {render_slot(@legend)}
        <.disclosure :if={@data != []} id={"#{@id}-data-toggle"} variant={:row} summary={@data_label}>
          {render_slot(@data)}
        </.disclosure>
      </div>
    </section>
    """
  end

  @legend_colors %{
    1 => "bg-chart-1-fill",
    2 => "bg-chart-2-fill",
    3 => "bg-chart-3-fill",
    4 => "bg-chart-4-fill",
    5 => "bg-chart-5-fill",
    6 => "bg-chart-6-fill",
    7 => "bg-chart-7-fill",
    8 => "bg-chart-8-fill",
    {:seq, 1} => "bg-seq-1",
    {:seq, 2} => "bg-seq-2",
    {:seq, 3} => "bg-seq-3",
    {:seq, 4} => "bg-seq-4",
    {:seq, 5} => "bg-seq-5",
    other: "bg-chart-other-fill",
    success: "bg-success-ink",
    error: "bg-error-ink",
    primary: "bg-primary",
    neutral: "bg-base-content/70"
  }

  @legend_strokes %{
    1 => "stroke-chart-1",
    2 => "stroke-chart-2",
    3 => "stroke-chart-3",
    4 => "stroke-chart-4",
    5 => "stroke-chart-5",
    6 => "stroke-chart-6",
    7 => "stroke-chart-7",
    8 => "stroke-chart-8",
    {:seq, 1} => "stroke-seq-1",
    {:seq, 2} => "stroke-seq-2",
    {:seq, 3} => "stroke-seq-3",
    {:seq, 4} => "stroke-seq-4",
    {:seq, 5} => "stroke-seq-5",
    other: "stroke-chart-other",
    success: "stroke-success-ink",
    error: "stroke-error-ink",
    primary: "stroke-primary",
    neutral: "stroke-base-content/70"
  }

  @doc """
  Chart legend: 10px dots with `text-xs` labels. An item's `value_label` ("412 W") shows its
  value at the end of its line: then the items form a grid of up to three columns of at least
  8rem, by the legend's own width (two in a phone card or a half-width card), labels end in an
  ellipsis, values right-aligned with tabular figures. `color` is a series number 1–8 (a
  `chart-N-fill` dot, ≥ 3:1 on the surface), `:other` (the grouped rest, `chart-other-fill`),
  a step of the sequential ramp `{:seq, 1..5}` for ordered categories, or `:success`, `:error`,
  `:primary`, `:neutral`. An item's `marker` is `:dot` (default),
  `:line` or `:dashed` (a 16px line in the series' line colour, ≥ 3:1, to key a line or a
  dashed reference line).

      <.legend items={[%{label: "Vermögen", color: 1}, %{label: "Einzahlungen", color: 3}]} />
      <.legend items={[%{label: "Kurs", color: 1, marker: :line},
                       %{label: "Einstand", color: 8, marker: :dashed}]} />
  """
  attr :items, :list, required: true
  attr :class, :any, default: nil
  attr :rest, :global

  def legend(assigns) do
    assigns = assign(assigns, :values?, Enum.any?(assigns.items, &(&1[:value_label] != nil)))

    ~H"""
    <ul
      class={[
        if(@values?,
          do: "setzkasten-legend-grid grid gap-x-6 gap-y-1 text-xs",
          else: "flex flex-wrap gap-x-4 gap-y-1 text-xs"
        ),
        @class
      ]}
      {@rest}
    >
      <li :for={item <- @items} class={["flex items-center gap-1.5", @values? && "min-w-0"]}>
        <.legend_marker marker={Map.get(item, :marker, :dot)} color={item.color} />
        <%= if @values? do %>
          <span class="min-w-0 flex-1 truncate" title={item.label}>{item.label}</span>
          <span class="shrink-0 tabular-nums">{item[:value_label]}</span>
        <% else %>
          {item.label}
        <% end %>
      </li>
    </ul>
    """
  end

  attr :marker, :atom, required: true
  attr :color, :any, required: true

  defp legend_marker(%{marker: :dot} = assigns) do
    ~H"""
    <span
      class={["size-2.5 shrink-0 rounded-full", Map.fetch!(legend_colors(), @color)]}
      aria-hidden="true"
    ></span>
    """
  end

  defp legend_marker(%{marker: marker} = assigns) when marker in [:line, :dashed] do
    ~H"""
    <svg
      class={["h-2.5 w-4 shrink-0", Map.fetch!(legend_strokes(), @color)]}
      viewBox="0 0 16 10"
      aria-hidden="true"
    >
      <line
        x1="0"
        y1="5"
        x2="16"
        y2="5"
        stroke-width="2"
        stroke-dasharray={@marker == :dashed && "4 2"}
      />
    </svg>
    """
  end

  defp legend_colors, do: @legend_colors
  defp legend_strokes, do: @legend_strokes
end
