import Lean.Data.Json
import Site.Html
import Site.Icons
import Site.Profile
import Site.Data
import Site.Style
import Site.Steam
import Site.IconFinder

/-!
# The page

`index.html` as a tree of typed nodes. It ships with the WakaTime snapshot
already rendered, so it reads complete with scripts off, to a crawler, or to a
chatbot fetching it.

The live refresh in `web/app.js` writes no markup of its own. Each kind of row
is made by one function here, and the page also carries that function's output
as a `<template>`, with `data-slot` marking what to fill in. `app.js` clones the
templates, so the snapshot and the live view share one definition.
-/

namespace Site.Page
open Site.Html Site.Icons Site.Data Lean

/-! ## Small builders -/

def attr (k v : String) : Attr := (k, v)
def cls (c : String) : Attr := ("class", c)
def span (c : String) (children : List Node) (attrs : List Attr := []) : Node := el "span" (cls c :: attrs) children
def svgRaw (attrs : String) (inner : String) : Node := .raw s!"<svg {attrs} aria-hidden=\"true\" focusable=\"false\">{inner}</svg>"
/-- A stroke icon for card and tile headings. -/
def glyph (inner : String) : Node := svgRaw "viewBox=\"0 0 24 24\"" inner

namespace Glyph
def sync := "<path d='M20 11a8 8 0 0 0-14.6-4.5L4 8M4 4v4h4M4 13a8 8 0 0 0 14.6 4.5L20 16m0 4v-4h-4'/>"
def mail := "<rect x='3' y='5' width='18' height='14' rx='2'/><path d='m3.5 6.5 8.5 6.5 8.5-6.5'/>"
def phone := "<path d='M5 3.5h3.5l1.8 4.6-2.4 1.6a11 11 0 0 0 6.4 6.4l1.6-2.4 4.6 1.8V19a2 2 0 0 1-2.2 2A17.5 17.5 0 0 1 3 5.7 2 2 0 0 1 5 3.5z'/>"
/-- The GitHub mark, filled. -/
def github := "<path fill='currentColor' stroke='none' d='M12 .3a12 12 0 0 0-3.8 23.4c.6.1.8-.3.8-.6v-2c-3.3.7-4-1.6-4-1.6-.6-1.4-1.4-1.8-1.4-1.8-1-.7.1-.7.1-.7 1.2.1 1.8 1.2 1.8 1.2 1 1.8 2.8 1.3 3.5 1 .1-.8.4-1.3.8-1.6-2.7-.3-5.5-1.3-5.5-5.9 0-1.3.5-2.4 1.2-3.2-.1-.3-.5-1.5.1-3.2 0 0 1-.3 3.3 1.2a11.5 11.5 0 0 1 6 0C17.3 4.7 18.3 5 18.3 5c.7 1.7.2 2.9.1 3.2.8.8 1.2 1.9 1.2 3.2 0 4.6-2.8 5.6-5.5 5.9.4.4.8 1.1.8 2.2v3.3c0 .3.2.7.8.6A12 12 0 0 0 12 .3'/>"
/-- A plain link mark, for profiles with no logo here. -/
def link := "<path d='M10 14a4 4 0 0 0 5.7 0l3.6-3.6a4 4 0 0 0-5.7-5.7L12 6.3M14 10a4 4 0 0 0-5.7 0l-3.6 3.6a4 4 0 0 0 5.7 5.7l1.6-1.6'/>"
end Glyph


/-! ## Colours and logos -/

private def hexVal (c : Char) : Nat :=
  if c.isDigit then c.toNat - '0'.toNat
  else if 'a' ≤ c ∧ c ≤ 'f' then c.toNat - 'a'.toNat + 10
  else if 'A' ≤ c ∧ c ≤ 'F' then c.toNat - 'A'.toNat + 10
  else 0

/-- A logo drawn in one grey (Apple's, say) says nothing about its item, so
the item keeps its own colour and the logo is drawn in it. -/
def isMonochrome (hex : String) : Bool :=
  match hex.toList with
  | ['#', r1, r2, g1, g2, b1, b2] =>
    let ch := fun a b => hexVal a * 16 + hexVal b
    let vs := [ch r1 r2, ch g1 g2, ch b1 b2]
    vs.foldl max 0 - vs.foldl min 255 < 26
  | _ => false

/-- A symbol id in `icons.svg`. -/
def slug (s : String) : String :=
  String.ofList (s.toLower.toList.map fun c => if c.isAlphanum then c else '-')

/-- Every logo, as `(symbol id, brand)`. -/
def allBrands : List (String × Brand) :=
  languageIcons.map (fun (k, b) => (s!"l-{slug k}", b)) ++
  (editorBrands.zipIdx.map fun ((_, b), i) => (s!"e-{i}", b)) ++
  (osBrands.zipIdx.map fun ((_, b), i) => (s!"o-{i}", b))

def languageLogo? (name : String) : Option (String × Brand) := do
  let key ← (languageIconNames.find? (·.1 == name.toLower)).map (·.2)
  let brand ← (languageIcons.find? (·.1 == key)).map (·.2)
  pure (s!"l-{slug key}", brand)

private def matchLogo (prefix_ : String) (table : List (List String × Brand)) (name : String) : Option (String × Brand) :=
  let lower := name.toLower
  (table.zipIdx.find? fun ((keys, _), _) => keys.any fun k => (lower.splitOn k).length > 1).map
    fun ((_, b), i) => (s!"{prefix_}-{i}", b)

def editorLogo? := matchLogo "e" editorBrands
def osLogo? := matchLogo "o" osBrands

def paletteAt (i : Nat) : String := Site.Style.palette[i % Site.Style.palette.length]!

/-- The colour an item is drawn in, and the logo symbol, if it has one. -/
def visual (logo? : Option (String × Brand)) (item : Item) (i : Nat) : String × Option String :=
  let base := item.color.getD (paletteAt i)
  match logo? with
  | some (id, b) => (if b.markup.isEmpty && isMonochrome b.color then base else b.color, some id)
  | none => (base, none)

def initials (name : String) : String :=
  let cs := name.toList.filter (· != ' ')
  match cs with
  | a :: b :: _ => String.ofList [a.toUpper, b]
  | [a] => String.ofList [a.toUpper]
  | [] => "?"

/-- A logo from the sprite, or the item's initials when it has none. -/
def logoNode (id? : Option String) (name : String) : Node :=
  match id? with
  | some id => .raw s!"<svg class=\"logo\" data-slot=\"logo\" aria-hidden=\"true\" focusable=\"false\"><use href=\"icons.svg#{id}\"></use></svg>"
  | none => span "initials" [txt (initials name)] [attr "data-slot" "logo", attr "aria-hidden" "true"]

/-- What a row shows: everything `app.js` would otherwise have to compute. -/
structure Row where
  name : String := ""
  value : String := ""
  /-- Inline custom properties: `--c` (colour), `--i` (stagger), and a size. -/
  style : String := ""
  logo : Node := span "initials" [] [attr "data-slot" "logo"]
  seconds : Float := 0
  /-- Position by hours, kept when the list is sorted by name. -/
  rank : String := ""

def nameSlot (n : String) : Node := span "name" [txt n] [attr "data-slot" "name"]
def valueSlot (v : String) : Node := span "value num" [txt v] [attr "data-slot" "value"]

def rowAttrs (r : Row) : List Attr :=
  [attr "style" r.style, attr "data-name" r.name, attr "data-seconds" (toString r.seconds.round.toUInt64.toNat), attr "title" s!"{r.name}: {r.value}"]

/-- One language as a horizontal lollipop on one line: rank by hours, logo,
name, then a stem out to its hours on the log axis (`--w`) with a dot at the
end, and the hours. -/
def lolliRow (r : Row) : Node :=
  el "li" (cls "lolli" :: rowAttrs r) [span "rank" [txt r.rank] [attr "data-slot" "rank"], r.logo, nameSlot r.name,
    span "track" [span "fill" []], valueSlot r.value]

/-- One editor as a vertical bar: its hours on the log axis (`--w`) as the
height and the logo below. Name and hours are in the legend underneath and in
the tooltip; the name is kept for screen readers. -/
def colRow (r : Row) : Node :=
  el "li" (cls "col" :: rowAttrs r) [span "plot" [span "bar" []], r.logo, nameSlot r.name]

def legendRow (r : Row) : Node :=
  el "li" (rowAttrs r) [r.logo, nameSlot r.name, valueSlot r.value]

def swatch : Node := span "swatch" [] [attr "data-slot" "logo", attr "aria-hidden" "true"]

/-! ## Charts from the snapshot -/

/-- A number to two decimals with trailing zeros dropped, the way JavaScript's
`String(Math.round(x * 100) / 100)` writes it, so `app.js` can tell an
unchanged row from a changed one by comparing attributes. -/
def fmtPct (x : Float) : String :=
  let n := (x.abs * 100).round.toUInt64.toNat
  let fp := n % 100
  let frac := if fp == 0 then "" else if fp % 10 == 0 then s!".{fp / 10}" else if fp < 10 then s!".0{fp}" else s!".{fp}"
  (if x < 0 && n != 0 then "-" else "") ++ s!"{n / 100}{frac}"

def rowStyle (color : String) (i : Nat) (extra : String) : String := s!"--c:{color};--i:{i};{extra}"

/-- `7` → `"07"`. -/
def pad2 (n : Nat) : String := if n < 10 then s!"0{n}" else toString n



/-- Lists show A–Z by default. Colours and ranks are handed out by hours
first, so an item keeps them whichever way the list is sorted. -/
def alphabetical (rows : List (String × Node)) : List Node :=
  (rows.mergeSort fun a b => a.1.toLower ≤ b.1.toLower).map (·.2)

/-- Both log axes run from 1h (the listing cutoff) up to a whole decade:
1,000h, or the next decade above the busiest item once one passes that. The
scale only moves when an item crosses a decade. -/
def axisTop (items : List Item) : Float :=
  let most := items.foldl (fun m it => max m (it.seconds / 3600)) 1
  max 1000 (Float.pow 10 (Float.ceil (Float.log10 most))) * 3600

/-- The axis marks: one per decade of hours, up to the top. -/
def axisTicks (top : Float) : List Nat :=
  [1, 10, 100, 1000, 10000, 100000].filter fun h => h.toFloat * 3600 ≤ top

/-- Hours on the log axis as a percent; never quite zero, so every item shows. -/
def logPos (seconds top : Float) (floor : Float := 1.5) : Float :=
  let topH := max 10 (top / 3600)
  max floor (Float.log10 (max 1 (seconds / 3600)) / Float.log10 topH * 100)

/-- Where each mark sits along a stem, as `--t1`, `--t2`… on the Languages body;
the gridlines and the axis labels both read them. -/
def axisStyle (top : Float) : String :=
  String.intercalate ";" <| (axisTicks top).zipIdx.map fun (h, i) =>
    s!"--t{i + 1}:{fmtPct (Float.log10 h.toFloat / Float.log10 (top / 3600) * 100)}%"

/-- The axis labels over the language stems. -/
def barAxis (top : Float) : Node :=
  el "div" [cls "bar-axis", attr "aria-hidden" "true"] [
    span "axis" ((axisTicks top).zipIdx.map fun (h, i) =>
      el "span" [attr "style" s!"--t:var(--t{i + 1})"] [txt s!"{groupThousands h}h"]) [attr "id" "languages-axis"]]

def languageRows (items : List Item) : List Node :=
  let top := axisTop items
  alphabetical <| items.zipIdx.map fun (it, i) => Prod.mk it.name <|
    let (color, id?) := visual ((languageLogo? it.name).orElse fun _ => it.logo) it i
    lolliRow { name := it.name, value := duration it.seconds, seconds := it.seconds, rank := pad2 (i + 1),
               style := rowStyle color i s!"--w:{fmtPct (logPos it.seconds top)}%", logo := logoNode id? it.name }

def editorRows (items : List Item) : List Node :=
  let top := axisTop items
  alphabetical <| items.zipIdx.map fun (it, i) => Prod.mk it.name <|
    let (color, icon) := visual ((editorLogo? it.name).orElse fun _ => it.logo) it i
    colRow { name := it.name, value := duration it.seconds, seconds := it.seconds,
             style := rowStyle color i s!"--w:{fmtPct (logPos it.seconds top)}%", logo := logoNode icon it.name }

/-- The editors' legend under the bars: logo, name and hours. -/
def editorLegend (items : List Item) : List Node :=
  alphabetical <| items.zipIdx.map fun (it, i) => Prod.mk it.name <|
    let (color, icon) := visual ((editorLogo? it.name).orElse fun _ => it.logo) it i
    legendRow { name := it.name, value := duration it.seconds, seconds := it.seconds,
                style := rowStyle color i "", logo := logoNode icon it.name }

/-- Gridlines for the editor bars, one per decade. -/
def editorTicks (items : List Item) : List Node :=
  let top := axisTop items
  (axisTicks top).map fun h =>
    el "li" [attr "style" s!"--y:{fmtPct (logPos (h.toFloat * 3600) top)}%"] [el "span" [] [txt s!"{groupThousands h}h"]]

/-- The waffle's legend: each system's hours (the squares show the share). -/
def systemRows (items : List Item) : List Node :=
  alphabetical <| items.zipIdx.map fun (it, i) =>
    let (color, icon) := visual ((osLogo? it.name).orElse fun _ => it.logo) it i
    Prod.mk it.name <| el "li" (rowAttrs { name := it.name, value := duration it.seconds, seconds := it.seconds, style := rowStyle color i "" })
      [logoNode icon it.name, nameSlot it.name, valueSlot (duration it.seconds)]

/-- How many of the waffle's 100 squares each item gets: its share, rounded
so the counts add up to 100 (largest remainders first), and at least one, so
no item vanishes. `app.js` does the same sums in the same order. -/
def waffleCounts (items : List Item) : List Nat := Id.run do
  let total := items.foldl (fun s it => s + it.seconds) 0
  if total ≤ 0 then return items.map fun _ => 0
  let shares : List Float := items.map fun it => it.seconds / total * 100
  let mut counts : List Nat := shares.map fun (x : Float) => max 1 x.floor.toUInt64.toNat
  let sum := counts.foldl (· + ·) 0
  if sum < 100 then
    -- Items raised to one already have more than their share.
    let frac := fun (x : Float) => x - x.floor
    let order := ((shares.zipIdx.filter fun ((x : Float), _) => x ≥ 1).mergeSort fun ((a : Float), i) ((b : Float), j) =>
      frac a > frac b || (frac a == frac b && i ≤ j)).map (·.2)
    for i in order.take (100 - sum) do
      counts := counts.set i (counts[i]! + 1)
  else
    for _ in [0:sum - 100] do
      -- Take from the biggest, the first of equals.
      let (_, big) := counts.zipIdx.foldl (init := (0, 0)) fun (m, mi) (c, i) => if c > m then (c, i) else (m, mi)
      counts := counts.set big (counts[big]! - 1)
  return counts

/-- The waffle's runs, A–Z: each system's colour and its number of squares.
The counts and colours come from the hours order; only the layout is
alphabetical. -/
def waffleRuns (items : List Item) : List (String × Nat) :=
  let runs := ((items.zip (waffleCounts items)).zipIdx.mergeSort fun a b => a.1.1.name.toLower ≤ b.1.1.name.toLower)
  runs.map fun ((it, n), i) => ((visual ((osLogo? it.name).orElse fun _ => it.logo) it i).1, n)

/-- The colour strip the squares look through: the 100 squares' colours in
order, then the first again, so the loop has no seam. `--seq` goes on the
grid; each square shows the part of it at its place minus `--shift`. -/
def waffleStyle (items : List Item) : String :=
  let tone := fun (c : String) => s!"oklch(from {c} clamp(var(--tone-min),l,var(--tone-max)) min(c,var(--chroma-max)) h)"
  let runs := waffleRuns items
  let (_, stops) := runs.foldl (init := (0, ([] : List String))) fun (k, acc) (c, n) =>
    (k + n, acc ++ [s!"{tone c} {fmtPct (k.toFloat / 101 * 100)}% {fmtPct ((k + n).toFloat / 101 * 100)}%"])
  match runs.head? with
  | none => ""
  | some (first, _) => s!"--seq:linear-gradient(90deg,{String.intercalate "," stops},{tone first} {fmtPct (100 / 101 * 100)}% 100%)"

/-- The waffle's 100 squares; `--i` is each one's place. -/
def waffleSquares (items : List Item) : List Node :=
  if items.isEmpty then [] else (List.range 100).map fun k => el "span" [attr "style" s!"--i:{k}"] []

def categoryParts (items : List Item) : List Node × List Node :=
  let total := items.foldl (fun s it => s + it.seconds) 0
  let parts := items.zipIdx.map fun (it, i) =>
    let color := paletteAt i
    let share := if total > 0 then it.seconds / total * 100 else 0
    ((it.name, el "span" [attr "style" (rowStyle color i s!"--w:{fmtPct share}%"), attr "data-name" it.name,
        attr "data-seconds" (toString it.seconds.round.toUInt64.toNat), attr "title" s!"{it.name}: {duration it.seconds}"] []),
     (it.name, legendRow { name := it.name, value := duration it.seconds, seconds := it.seconds, style := rowStyle color i "", logo := swatch }))
  (alphabetical (parts.map (·.1)), alphabetical (parts.map (·.2)))

/-- Digits that roll into place. Each reel holds 0–9 twice and rests on the
second run, so it spins past a full turn first; the resting offset is inline,
so with motion off the number is simply there. -/
def odometer (value : String) : Node :=
  let (_, nodes) := value.toList.foldl (init := (0, ([] : List Node))) fun (p, acc) c =>
    if c.isDigit then
      let d := c.toNat - '0'.toNat
      let reel := (List.range 20).map fun k => el "span" [] [txt (toString (k % 10))]
      (p + 1, acc ++ [span "digit" [el "span" [cls "reel", attr "style" s!"--p:{p};transform:translateY(-{d + 10}em)"] reel]])
    else (p, acc ++ [el "span" [] [txt c.toString]])
  span "odo num" nodes [attr "data-field" "total", attr "aria-label" value]

/-! ## Sections -/

def pageTitle : String := s!"{profile.name} — {profile.title}"

def panelHead (n title : String) (note : List Node) (extra : List Node := []) : Node :=
  el "header" [cls "panel-head"] ([span "kicker" [txt s!"{n} /"], el "h2" [] [txt title]] ++ note ++ extra)

def meta_ (field text : String) : Node := span "meta" [txt text] [attr "data-field" field]

def tracked (n : Nat) : String := s!"{n} tracked"




/-- Contact links for the header: a tag and the value itself. -/
def readout (cls_ label field value sub : String) (subField : String := s!"{field}-sub") : Node :=
  el "div" [cls s!"readout {cls_}"] [
    el "h3" [cls "label"] [txt label],
    span "big" [txt value] [attr "data-field" field],
    span "sub" [txt sub] [attr "data-field" subField]]

/-- The four headline numbers, in the header beside the name. -/
def summary (s? : Option Stats) : Node :=
  let s := s?.getD default
  let dash := "—"
  let has := s?.isSome
  let best := s.bestDay.map fun (d, secs) => (duration secs, s!"on {longDate d}")
  el "section" [cls "summary", attr "aria-label" "Summary"] [
    el "div" [cls "readout total"] [
      el "h3" [cls "label"] [txt "Hours on record"],
      span "big" [if has then odometer (wholeHours s.totalSeconds) else span "odo num" [txt dash] [attr "data-field" "total"],
        el "small" [] [txt "h"]],
      span "sub" [txt "all editors · all projects"]],
    readout "" "Daily average" "daily" (if has then duration s.dailyAverageSeconds else dash) "per active day",
    readout "" "Longest day" "best" ((best.map (·.1)).getD dash) ((best.map (·.2)).getD ""),
    readout "" "Days on record" "days" (if has then groupThousands s.days else dash) (if has then s!"since {longDate s.start}" else "")]

/-- Contact links as icons: they are for clicking, so the address itself is
only in the tooltip and the accessible name. -/
def comms : Node :=
  let link (icon label value href : String) (ext : Bool := false) :=
    el "a" ([attr "href" href, attr "title" s!"{label}: {value}", attr "aria-label" s!"{label}: {value}"] ++
        (if ext then [attr "target" "_blank", attr "rel" "me noopener"] else []))
      [glyph icon]
  let handle := (profile.githubUrl.splitOn "/").getLast?.getD profile.githubUrl
  el "nav" [cls "comms", attr "aria-label" "Contact"] (
    [link Glyph.mail "Email" profile.email s!"mailto:{profile.email}",
     link Glyph.phone "Phone" profile.phone s!"tel:{profile.phoneLink}",
     link Glyph.github "GitHub" handle profile.githubUrl true] ++
    profile.otherProfiles.map fun (label, url) => link Glyph.link label (url.replace "https://" "") url true)

def bridge (s? : Option Stats) : Node :=
  el "header" [cls "bridge"] [
    el "div" [cls "ident"] [
      el "h1" [] [txt profile.name, el "span" [attr "aria-hidden" "true"] [txt "."]],
      el "p" [cls "role"] [txt (if profile.location.isEmpty then profile.title else s!"{profile.title} · {profile.location}")]],
    summary s?,
    comms,
    el "div" [cls "helm"] [
      el "div" [cls "sort", attr "role" "group", attr "aria-label" "Sort lists", attr "hidden" ""] [
        el "span" [cls "label"] [txt "Sort"],
        el "button" [attr "type" "button", attr "data-sort" "name", attr "aria-pressed" "true"] [txt "A–Z"],
        el "button" [attr "type" "button", attr "data-sort" "hours", attr "aria-pressed" "false"] [txt "Hours"]],
      el "div" [cls "clock"] [
        el "time" [cls "time mono", attr "data-field" "clock"] [txt "--:--:--"],
        el "span" [cls "label", attr "data-field" "date"] [txt "UTC"]],
      span "status" [el "i" [] [], el "span" [attr "id" "status-label"] [txt "Snapshot"]] [attr "id" "status", attr "data-state" "snapshot", attr "role" "status"],
      el "button" [cls "btn", attr "type" "button", attr "id" "sync", attr "hidden" "", attr "aria-label" "Refresh WakaTime data"] [glyph Glyph.sync, txt "Refresh"]]
  ]

/-- Hours as `"630h"`, or `"15.9h"` under a hundred. -/
def gameHours (h : Float) : String :=
  if h ≥ 100 then s!"{groupThousands h.round.toUInt64.toNat}h"
  else s!"{fmtPct ((h * 10).round / 10)}h"

/-- Achievements as a ring that closes as they are earned, the share inside. -/
def achievementRing (got total : Nat) : Node :=
  let p := if total > 0 then got.toFloat / total.toFloat * 100 else 0
  el "div" [cls "ring", attr "title" s!"{got} of {total} achievements"] [
    el "svg" [attr "viewBox" "0 0 36 36", attr "aria-hidden" "true"] [
      el "circle" [cls "track", attr "r" "15.9155", attr "cx" "18", attr "cy" "18"] [],
      el "circle" [cls "arc", attr "r" "15.9155", attr "cx" "18", attr "cy" "18", attr "transform" "rotate(-90 18 18)",
        attr "stroke-dasharray" s!"{fmtPct p} {fmtPct (100 - p)}"] []],
    span "num" [txt s!"{p.round.toUInt64.toNat}%"]]

def steamPanel (p : Steam.Profile) : Node :=
  let chips := (p.level.map (s!"Level {·}")).toList ++ (p.games.map (s!"{·} games")).toList
  let gameIcon (g : Steam.Game) : Node := match g.icon with
    | some uri => .void "img" [cls "gicon", attr "src" uri, attr "alt" "", attr "width" "16", attr "height" "16"]
    | none => span "initials" [txt (initials g.name)] [attr "aria-hidden" "true", attr "style" "--c:#66c0f4"]
  el "section" [cls "panel steam", attr "aria-label" "Steam"] [
    panelHead "00" "Steam" [],
    el "div" [cls "body"] ([
      el "div" [cls "steam-id"] ((p.avatar.map fun a => Node.void "img" [cls "avatar", attr "src" a, attr "alt" "", attr "width" "44", attr "height" "44"]).toList ++ [
        el "div" [] [
          el "a" [cls "persona", attr "href" (Steam.profileUrl profile.steam), attr "target" "_blank", attr "rel" "me noopener"]
            [txt (p.name.getD profile.steam), el "span" [attr "aria-hidden" "true"] [txt " ↗"]],
          el "p" [cls "label"] [txt (" · ".intercalate chips)]],
        el "div" [cls "fortnight"] (match p.recentHours with
          | some h => [span "big num" [txt (gameHours h)], span "label" [txt "past 2 weeks"]]
          | none => [])]),
      el "h3" [cls "label"] [txt "Most played"],
      el "ol" [cls "games"] (p.top.zipIdx.map fun (g, i) =>
        let most := p.top.foldl (fun m g => max m g.hours) 1
        el "li" [attr "style" s!"--i:{i};--w:{fmtPct (g.hours / most * 100)}%", attr "title" s!"{g.name}: {gameHours g.hours}"]
          [span "rank" [txt (pad2 (i + 1))], gameIcon g, el "span" [cls "name"] [txt g.name], el "span" [cls "value"] [txt (gameHours g.hours)],
           span "track" [span "fill" []]])
    ] ++ (if p.recent.isEmpty then [] else [
      el "h3" [cls "label"] [txt "Recently played"],
      el "ol" [cls "recent"] (p.recent.map fun g =>
        el "li" [] ([match g.capsule with
            | some src => Node.void "img" [cls "capsule", attr "src" src, attr "alt" "", attr "width" "92", attr "height" "34", attr "loading" "lazy"]
            | none => span "capsule" [] []] ++ [
          el "div" [] [el "p" [cls "name"] [txt g.name],
            el "p" [cls "label"] [txt (s!"{gameHours g.hours}" ++ ((g.lastPlayed.map (s!" · {·}")).getD "") ++
              ((g.achievements.map fun (a, n) => s!" · {a}/{n} achievements").getD ""))]]] ++
          (match g.achievements with
            | some (a, n) => [achievementRing a n]
            | none => [])))]))
  ]

def bay (s? : Option Stats) (steam? : Option Steam.Profile) : Node :=
  let s := s?.getD default
  let (catSegs, catRows) := categoryParts s.categories
  -- Panels are numbered from 00 in reading order, column by column: Steam
  -- (when shown), Operating systems, Time allocation, Languages, Editors.
  let num (k : Nat) := pad2 (k + if steam?.isSome then 1 else 0)
  -- With no Steam panel, Languages takes the left column too.
  el "main" [cls (if steam?.isSome then "bay" else "bay no-steam"), attr "id" "main"] [
   el "div" [cls "leftcol"] ([
    el "div" [cls "alert", attr "id" "alert", attr "role" "alert", attr "hidden" ""] []] ++
    (if profile.bio.isEmpty then [] else [el "p" [cls "bio"] [txt profile.bio]]) ++
    (steam?.map steamPanel).toList),
    el "section" [cls "panel langs", attr "aria-label" "Languages and frameworks"] [
      panelHead (num 2) "Languages & frameworks" [meta_ "languages-count" (tracked s.languages.length), span "meta scale" [txt "log scale"] []],
      el "div" [cls "body", attr "id" "languages-body", attr "style" (axisStyle (axisTop s.languages))] [
        barAxis (axisTop s.languages),
        el "ol" [cls "lollis", attr "data-list" "languages", attr "data-sortable" "",
          attr "style" s!"--rows:{max 1 s.languages.length}"] (languageRows s.languages)]
    ],
    el "section" [cls "panel editors", attr "aria-label" "Editors"] [
      panelHead (num 3) "Editors & tools" [meta_ "editors-count" (tracked s.editors.length), span "meta scale" [txt "log scale"] []],
      el "div" [cls "body"] [
        el "div" [cls "chart", attr "style" s!"--n:{max 1 s.editors.length}"] [
          el "ol" [cls "vticks", attr "data-list" "ticks", attr "aria-hidden" "true"] (editorTicks s.editors),
          el "ol" [cls "columns", attr "data-list" "editors", attr "data-sortable" ""] (editorRows s.editors)],
        el "ol" [cls "legend ed-legend", attr "data-list" "editor-legend", attr "data-sortable" ""] (editorLegend s.editors)]
    ],
    el "section" [cls "panel systems", attr "aria-label" "Operating systems"] [
      panelHead (num 0) "Operating systems" [span "meta" [txt "■ = 1%"] [attr "title" "Each square is 1% of the time"]],
      el "div" [cls "body"] [
        el "div" [cls "waffle", attr "data-list" "waffle", attr "role" "img", attr "style" (waffleStyle s.systems),
          attr "aria-label" "Share of coding time by operating system, in 100 squares"] (waffleSquares s.systems),
        el "ol" [cls "legend", attr "data-list" "systems", attr "data-sortable" ""] (systemRows s.systems)]
    ],
    el "section" [cls "panel cats", attr "aria-label" "Time allocation"] [
      panelHead (num 1) "Time allocation" [meta_ "categories-count" s!"top {s.categories.length}"],
      el "div" [cls "body"] [
        el "div" [cls "stack", attr "data-list" "stack", attr "data-sortable" "", attr "aria-hidden" "true"] catSegs,
        el "ol" [cls "legend", attr "data-list" "categories", attr "data-sortable" ""] catRows]
    ]
  ]

def strip (s? : Option Stats) (buildDate : String) : Node :=
  let period := match s? with
    | some s => s!"{longDate s.start} – {longDate s.end}"
    | none => "—"
  el "footer" [cls "strip"] [
    el "span" [] [el "i" [] [], txt "Source ", el "b" [] [txt "WakaTime"]],
    el "ul" [cls "feeds", attr "aria-label" "Feed status"] (["summary", "languages", "editors", "systems", "categories"].map fun f =>
      el "li" [attr "data-feed" f, attr "data-state" (if s?.isSome then "cached" else "idle")] [
        el "span" [] [txt f], el "b" [] [txt (if s?.isSome then "cached" else "—")]]),
    el "span" [] [txt "Record period ", el "b" [attr "data-field" "range"] [txt period]],
    el "span" [attr "data-field" "synced"] [txt (if s?.isSome then "From last build" else "Not synced")],
    el "span" [cls "end"] [txt s!"Compiled {buildDate} · ", el "a" [attr "href" "https://lean-lang.org/"] [txt "Lean 4"],
      txt " · ", el "a" [attr "href" "llms.txt"] [txt "llms.txt"]]
  ]

/-! ## What `app.js` needs -/

def blank : Row := { style := "" }

/-- Every row kind, empty, for `app.js` to clone. SVG pieces are wrapped in an
`<svg>` so the parser puts them in the SVG namespace. -/
def templates : List Node :=
  let tpl (id : String) (body : Node) := el "template" [attr "id" s!"tpl-{id}"] [body]
  [ tpl "language" (lolliRow blank),
    tpl "editor" (colRow blank),
    tpl "legend" (legendRow blank),
    tpl "part" (el "span" [] []),
    tpl "tick" (el "li" [] [el "span" [] []]),
    tpl "icon" (.raw "<svg class=\"logo\" data-slot=\"logo\" aria-hidden=\"true\" focusable=\"false\"><use></use></svg>"),
    tpl "initials" (span "initials" [] [attr "data-slot" "logo", attr "aria-hidden" "true"]),
    tpl "swatch" swatch,
    tpl "digit" (span "digit" [el "span" [cls "reel"] ((List.range 20).map fun k => el "span" [] [txt (toString (k % 10))])]) ]

/-- The hand-picked logos and those found in icon libraries, by symbol id. -/
def brandsWith (found : List IconFinder.Found) : List (String × Brand) :=
  allBrands ++ found.map fun f => (f.id, f.brand)

def config (found : List IconFinder.Found) : Json :=
  let w := profile.wakatime
  let ofKind := fun k => found.filter (·.kind == k)
  let brandJson := (brandsWith found).map fun (id, b) =>
    (id, Json.mkObj [("color", b.color), ("mono", toJson (b.markup.isEmpty && isMonochrome b.color))])
  let keyed (pre : String) (t : List (List String × Brand)) :=
    Json.arr (t.zipIdx.map fun ((keys, _), i) => Json.arr #[toJson keys, toJson s!"{pre}-{i}"]).toArray
  Json.mkObj [
    ("shareBase", w.shareBase),
    ("feeds", Json.mkObj [("summary", w.summary), ("languages", w.languages), ("editors", w.editors),
      ("systems", w.systems), ("categories", w.categories)]),
    ("ignored", toJson ignoredNames),
    ("aliases", Json.mkObj (aliases.map fun (a, b) => (a, toJson b))),
    ("minListedSeconds", toJson minListedSeconds),
    ("categoryLimit", toJson categoryLimit),
    ("palette", toJson Site.Style.palette),
    -- Found logos come after the hand-picked ones, which win; they match by
    -- whole name, as the lookup did.
    ("languageNames", Json.mkObj ((ofKind .language).map (fun f => (f.name, toJson f.id)) ++
      languageIconNames.map fun (n, k) => (n, toJson s!"l-{slug k}"))),
    ("editorKeys", Json.arr ((keyed "e" editorBrands).getArr?.toOption.getD #[] ++
      ((ofKind .editor).map fun f => Json.arr #[toJson [f.name], toJson f.id]).toArray)),
    ("osKeys", Json.arr ((keyed "o" osBrands).getArr?.toOption.getD #[] ++
      ((ofKind .system).map fun f => Json.arr #[toJson [f.name], toJson f.id]).toArray)),
    ("brands", Json.mkObj (brandJson.map fun (id, j) => (id, j)))
  ]

/-- JSON for a `<script>` element: `<` is written as `\u003c`, so no string
in it can close the element. -/
def scriptJson (j : Json) : Node := .raw ("\\u003c".intercalate (j.compress.splitOn "<"))

/-! ## Search engines and chatbots -/

def knowsAbout (s? : Option Stats) : List String :=
  profile.skills ++ ((s?.map (·.languages)).getD [] |>.take 10 |>.map (·.name) |>.filter (!profile.skills.contains ·))

def structuredData (s? : Option Stats) (buildDate : String) : Json :=
  let person := Json.mkObj (([
    ("@type", "Person"), ("@id", s!"{profile.siteUrl}#person"),
    ("name", profile.name), ("givenName", profile.firstName), ("familyName", profile.lastName),
    ("jobTitle", profile.title), ("description", if profile.bio.isEmpty then profile.description else profile.bio),
    ("url", profile.siteUrl), ("email", s!"mailto:{profile.email}"), ("telephone", profile.phone),
    ("sameAs", toJson (profile.githubUrl :: profile.otherProfiles.map (·.2))),
    ("knowsAbout", toJson (knowsAbout s?))
  ] : List (String × Json)) ++ (if profile.location.isEmpty then [] else [("homeLocation", Json.mkObj [("@type", "Place"), ("name", profile.location)])]))
  Json.mkObj [
    ("@context", "https://schema.org"), ("@type", "ProfilePage"),
    ("url", profile.siteUrl), ("name", pageTitle), ("dateModified", buildDate),
    ("mainEntity", person)
  ]

/-- Tux on a dark tile. -/
def favicon : String :=
  "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64' width='64' height='64'>" ++
  "<defs><linearGradient id='bgGrad' x1='0%' y1='0%' x2='100%' y2='100%'><stop offset='0%' stop-color='#0e1722'/><stop offset='100%' stop-color='#06090e'/></linearGradient></defs>" ++
  "<rect x='2' y='2' width='60' height='60' rx='14' fill='url(#bgGrad)' stroke='#e0141e' stroke-opacity='0.35' stroke-width='2'/>" ++
  "<g transform='translate(6.4 5) scale(2.15)'>" ++
  "<path d='M12 1.5c-2.6 0-4.3 2.1-4.3 4.9 0 1.3.3 2.2-.6 3.6C5.6 12.2 4.5 14.3 4.5 16.6c0 3.3 3.2 5.4 7.5 5.4s7.5-2.1 7.5-5.4c0-2.3-1.1-4.4-2.6-6.6-.9-1.4-.6-2.3-.6-3.6 0-2.8-1.7-4.9-4.3-4.9z' fill='#1f1f1f' stroke='#5b6472' stroke-width='.5'/>" ++
  "<path d='M12 8.4c-2.1 0-3.7 2.7-3.7 6.3 0 3.1 1.6 5.2 3.7 5.2s3.7-2.1 3.7-5.2c0-3.6-1.6-6.3-3.7-6.3z' fill='#f5f5f5'/>" ++
  "<ellipse cx='10.5' cy='5.4' rx='1' ry='1.3' fill='#fff'/><ellipse cx='13.5' cy='5.4' rx='1' ry='1.3' fill='#fff'/>" ++
  "<circle cx='10.8' cy='5.7' r='.5' fill='#111'/><circle cx='13.2' cy='5.7' r='.5' fill='#111'/>" ++
  "<path d='M9.6 7.7c0-.8 1.1-1.3 2.4-1.3s2.4.5 2.4 1.3c0 .7-1.2 1.6-2.4 1.6s-2.4-.9-2.4-1.6z' fill='#f6b40e'/>" ++
  "<path d='M4.6 19.4c.7-1.3 2.9-1.5 4.2-.6 1.1.8 1.5 2.2.6 3-.9.9-3.2.9-4.3.2-.8-.6-.9-1.7-.5-2.6z' fill='#f6b40e'/>" ++
  "<path d='M19.4 19.4c-.7-1.3-2.9-1.5-4.2-.6-1.1.8-1.5 2.2-.6 3 .9.9 3.2.9 4.3.2.8-.6.9-1.7.5-2.6z' fill='#f6b40e'/>" ++
  "</g></svg>"

/-- Percent-encode for a `data:` URI, as JavaScript's `encodeURIComponent` does. -/
def uriEncode (s : String) : String :=
  let hex := "0123456789ABCDEF".toList.toArray
  String.join (s.toUTF8.toList.map fun (u : UInt8) => let b := u.toNat;
    let c := Char.ofNat b
    if b < 128 && (c.isAlphanum || "-_.!~*'()".toList.contains c) then c.toString
    else s!"%{hex[b / 16]!}{hex[b % 16]!}")

def head (s? : Option Stats) (buildDate : String) : Node :=
  let named (k v : String) := Node.void "meta" [attr "name" k, attr "content" v]
  let prop (k v : String) := Node.void "meta" [attr "property" k, attr "content" v]
  let image := s!"{profile.siteUrl}social-card.png"
  el "head" [] [
    .void "meta" [attr "charset" "utf-8"],
    named "viewport" "width=device-width, initial-scale=1",
    el "title" [] [txt pageTitle],
    .void "link" [attr "rel" "canonical", attr "href" profile.siteUrl],
    named "description" profile.description,
    named "author" profile.name,
    named "robots" "index, follow, max-image-preview:large",
    named "color-scheme" "dark",
    named "theme-color" Site.Style.console.bg,
    prop "og:type" "profile", prop "og:site_name" profile.name, prop "og:url" profile.siteUrl,
    prop "og:title" pageTitle, prop "og:description" profile.description,
    prop "og:image" image, prop "og:image:width" "1200", prop "og:image:height" "630",
    prop "og:image:alt" s!"{pageTitle}: WakaTime coding statistics card", prop "og:locale" "en_US",
    prop "profile:first_name" profile.firstName, prop "profile:last_name" profile.lastName,
    named "twitter:card" "summary_large_image", named "twitter:title" pageTitle,
    named "twitter:description" profile.description, named "twitter:image" image,
    .void "link" [attr "rel" "icon", attr "type" "image/svg+xml", attr "href" s!"data:image/svg+xml,{uriEncode favicon}"],
    .void "link" [attr "rel" "alternate", attr "type" "text/plain", attr "href" "llms.txt", attr "title" "Plain-text profile for AI assistants"],
    .void "link" [attr "rel" "me", attr "href" profile.githubUrl],
    el "style" [] [.raw Site.Style.stylesheet],
    el "script" [attr "type" "application/ld+json"] [scriptJson (structuredData s? buildDate)]
  ]

def page (s? : Option Stats) (steam? : Option Steam.Profile) (found : List IconFinder.Found) (buildDate : String) : String :=
  "<!doctype html>" ++ render (el "html" [attr "lang" "en"] [
    head s? buildDate,
    el "body" [] ([
      el "div" [cls "deck"] [bridge s?, bay s? steam?, strip s? buildDate],
      el "script" [attr "type" "application/json", attr "id" "config"] [scriptJson (config found)]
    ] ++ templates ++ [
      el "script" [attr "type" "module", attr "src" "app.js"] [],
      el "script" [attr "defer" "", attr "src" "https://static.cloudflareinsights.com/beacon.min.js",
        attr "data-cf-beacon" (Json.compress (Json.mkObj [("token", profile.cloudflareAnalyticsToken)]))] []
    ])
  ])

/-! ## The icon sprite -/

def sprite (found : List IconFinder.Found) : String :=
  let symbol := fun ((id, b) : String × Brand) =>
    let art := if b.markup.isEmpty then s!"<path d=\"{escape b.path}\"/>" else b.markup
    s!"<symbol id=\"{id}\" viewBox=\"{escape b.viewBox}\">{art}</symbol>"
  "<svg xmlns=\"http://www.w3.org/2000/svg\">" ++ String.join ((brandsWith found).map symbol) ++ "</svg>"

end Site.Page
