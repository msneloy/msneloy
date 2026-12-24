import Lean.Data.Json
import Site.Icons

/-!
# WakaTime data

The build fetches the public WakaTime share feeds into `.cache/wakatime/` and
this module turns them into a `Stats` value, so the page ships with real
numbers baked in: search engines and chatbots read them without running any
script, and visitors see them before the live refresh in `web/app.js` lands.

The cleaning rules live here once. The page hands them to `app.js` in its
config, so the snapshot and the live refresh can never disagree.
-/

namespace Site.Data
open Lean

/-- Feed names that WakaTime reports but that mean nothing on a chart. -/
def ignoredNames : List String := ["Other", "Unknown", "Unknown Language", "Unmapped Runtime"]

/-- Names shown differently from how WakaTime reports them. -/
def aliases : List (String × String) := [
  ("Antigravity Desktop", "Antigravity"),
  ("Browser", "Brave"),
  ("Git Config", "Git"),
  ("Unknown Editor", "Ghost Mode"),
  ("Unknown OS", "Android")
]

/-- Languages and editors are listed once they cross an hour. -/
def minListedSeconds : Float := 3600

/-- How many categories the categories card shows. -/
def categoryLimit : Nat := 8

structure Item where
  name : String
  seconds : Float
  /-- WakaTime's own colour for the item, when it gives a valid one. -/
  color : Option String := none
  /-- A logo found in an icon library (`Site/IconFinder.lean`) as its symbol
  id and brand, for an item the hand-picked tables do not cover. -/
  logo : Option (String × Site.Icons.Brand) := none
  deriving Inhabited

structure Stats where
  totalSeconds : Float
  dailyAverageSeconds : Float
  /-- First and last tracked day, as `YYYY-MM-DD`. -/
  start : String
  «end» : String
  days : Nat
  bestDay : Option (String × Float)
  languages : List Item
  editors : List Item
  systems : List Item
  categories : List Item
  deriving Inhabited

/-! ## Formatting -/

/-- `1234567` → `"1,234,567"`. -/
def groupThousands (n : Nat) : String :=
  let digits := (toString n).toList.reverse
  let rec go : List Char → Nat → List Char
    | [], _ => []
    | c :: cs, i => (if i > 0 && i % 3 == 0 then [',', c] else [c]) ++ go cs (i + 1)
  String.ofList (go digits 0).reverse

/-- Seconds as `"3,064h 12m"`, or `"45m"` under an hour. -/
def duration (seconds : Float) : String :=
  let minutes := (seconds / 60).floor.toUInt64.toNat
  let h := minutes / 60
  let m := minutes % 60
  let mm := if m < 10 then s!"0{m}" else toString m
  if h == 0 then s!"{m}m" else s!"{groupThousands h}h {mm}m"

/-- Whole hours, `"3,064"`. -/
def wholeHours (seconds : Float) : String := groupThousands (seconds / 3600).floor.toUInt64.toNat

private def months : Array String :=
  #["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

/-- `"2020-11-17"` → `"Nov 2020"`. -/
def monthYear (date : String) : String :=
  match date.splitOn "-" with
  | y :: m :: _ => match m.toNat? with
    | some k => if 1 ≤ k ∧ k ≤ 12 then s!"{months[k - 1]!} {y}" else date
    | none => date
  | _ => date

/-- `"2021-03-26"` → `"26 Mar 2021"`. -/
def longDate (date : String) : String :=
  match date.splitOn "-" with
  | [y, m, d] => match m.toNat?, d.toNat? with
    | some k, some day => if 1 ≤ k ∧ k ≤ 12 then s!"{day} {months[k - 1]!} {y}" else date
    | _, _ => date
  | _ => date

/-- A `#rgb` or `#rrggbb` colour. Anything else from a feed is dropped, since
it ends up inside a `style` attribute. -/
def isHexColor (s : String) : Bool :=
  let cs := s.toList
  match cs with
  | '#' :: rest => (rest.length == 3 || rest.length == 6) && rest.all Char.isHexDigit
  | _ => false

/-! ## Reading the feeds -/

private def num (j : Json) (key : String) : Option Float :=
  match j.getObjVal? key with
  | .ok v => match v.getNum? with
    | .ok n => some n.toFloat
    | .error _ => none
  | .error _ => none

private def str (j : Json) (key : String) : Option String :=
  match j.getObjVal? key >>= Json.getStr? with
  | .ok s => some s
  | .error _ => none

private def obj (j : Json) (key : String) : Option Json :=
  match j.getObjVal? key with
  | .ok v => some v
  | .error _ => none

/-- Clean one feed's items: rename, add up names that now coincide, drop the
meaningless and the tiny, keep the busiest first. -/
def cleanItems (data : Json) (minSeconds : Float := 60) : List Item :=
  let entries := match data.getArr? with
    | .ok arr => arr.toList
    | .error _ => []
  let items : List Item := entries.filterMap fun e => do
    let raw := (← str e "name").trimAscii.toString
    let name := ((aliases.find? (·.1 == raw)).map (·.2)).getD raw
    let seconds ← num e "total_seconds"
    if name.isEmpty || ignoredNames.contains raw || ignoredNames.contains name then none
    else pure { name, seconds, color := (str e "color").filter isHexColor }
  -- Busiest first, so a merged item keeps the colour of its larger part.
  let merged := (items.mergeSort (fun a b => a.seconds > b.seconds)).foldl (init := ([] : List Item)) fun acc it =>
    if acc.any (·.name == it.name) then
      acc.map fun a => if a.name == it.name then { a with seconds := a.seconds + it.seconds } else a
    else acc ++ [it]
  (merged.filter fun it => it.seconds ≥ minSeconds && it.seconds ≥ 60).mergeSort (fun a b => a.seconds > b.seconds)

private def readFeed (dir : System.FilePath) (feed : String) : IO (Option Json) := do
  let path := dir / s!"{feed}.json"
  unless ← path.pathExists do return none
  match Json.parse (← IO.FS.readFile path) with
  | .ok j => return obj j "data"
  | .error _ => return none

/-- Read the cached feeds. `none` when any of them is missing or unreadable:
the page then ships without numbers and `app.js` fills them in. -/
def load (dir : System.FilePath) : IO (Option Stats) := do
  let some summary ← readFeed dir "summary" | return none
  let some languages ← readFeed dir "languages" | return none
  let some editors ← readFeed dir "editors" | return none
  let some systems ← readFeed dir "systems" | return none
  let some categories ← readFeed dir "categories" | return none
  return do
    let total ← obj summary "grand_total"
    let range ← obj summary "range"
    let totalSeconds ← (num total "total_seconds_including_other_language").orElse fun _ => num total "total_seconds"
    let daily ← (num total "daily_average_including_other_language").orElse fun _ => num total "daily_average"
    let start := ((str range "start").getD "").take 10 |>.toString
    let «end» := ((str range "end").getD "").take 10 |>.toString
    let days := ((num range "days_including_holidays").getD 0).toUInt64.toNat
    let bestDay := (obj summary "best_day").bind fun b => do
      pure ((← str b "date"), (← num b "total_seconds"))
    pure {
      totalSeconds, dailyAverageSeconds := daily, start, «end», days, bestDay
      languages := cleanItems languages minListedSeconds
      editors := cleanItems editors minListedSeconds
      systems := cleanItems systems
      categories := (cleanItems categories).take categoryLimit
    }

end Site.Data
