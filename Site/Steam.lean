import Site.Data

/-!
# Steam

Steam's Web API needs a key, which this site does not have yet, so the build
reads two public sources instead, both keyless:

* the `steam-stat` README card (steam-stat.vercel.app), whose owner holds a
  key: the top five owned games with hours and icons, and the avatar;
* the public profile page: level, game and badge counts, hours in the last two
  weeks, and the recently played games with hours, last-played date and
  achievements.

Both are scraped, so every field is optional and anything unreadable is left
out; with nothing readable the panel is not shown. When a key arrives, this
module is the only thing to replace.
-/

namespace Site.Steam
open Site.Data

structure Game where
  name : String
  hours : Float
  /-- A small icon as a `data:` URI (from the card). -/
  icon : Option String := none
  appid : Option String := none
  /-- `"22 Dec"` -/
  lastPlayed : Option String := none
  achievements : Option (Nat × Nat) := none
  /-- Path of the downloaded capsule image under `dist/`, once fetched. -/
  capsule : Option String := none
  deriving Inhabited

structure Profile where
  name : Option String := none
  avatar : Option String := none
  level : Option Nat := none
  games : Option Nat := none
  badges : Option Nat := none
  recentHours : Option Float := none
  /-- Most played: the card's top five, plus any recent game with at least as
  many hours as the fifth (family-shared games never reach the card). -/
  top : List Game := []
  recent : List Game := []
  deriving Inhabited

/-! ## Text helpers -/

/-- The text after the first `marker`. -/
def after (s marker : String) : Option String :=
  match s.splitOn marker with
  | _ :: rest@(_ :: _) => some (marker.intercalate rest)
  | _ => none

/-- The text before the first `stop` (all of it when there is none). -/
def upTo (s stop : String) : String := (s.splitOn stop).headD s

def between (s start stop : String) : Option String := (after s start).map (upTo · stop)

def trim (s : String) : String := s.trimAscii.toString

def unescape (s : String) : String :=
  [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&#039;", "'")].foldl
    (fun acc (k, v) => acc.replace k v) s

/-- Markup with its tags dropped. -/
def stripTags (s : String) : String :=
  let (_, out) := s.toList.foldl (init := (false, ([] : List Char))) fun (inTag, acc) c =>
    if c == '<' then (true, acc) else if c == '>' then (false, acc) else if inTag then (true, acc) else (false, c :: acc)
  String.ofList out.reverse

/-- `"1,234.5"` → `1234.5`. -/
def parseNumber (s : String) : Option Float :=
  let t := trim (s.replace "," "")
  match t.splitOn "." with
  | [w] => w.toNat?.map (·.toFloat)
  | [w, f] => do
    let wn ← (if w.isEmpty then some 0 else w.toNat?)
    let fn ← f.toNat?
    pure (wn.toFloat + fn.toFloat / (10 : Float) ^ f.length.toFloat)
  | _ => none

def isBase64 (s : String) : Bool := s.all fun c => c.isAlphanum || c == '+' || c == '/' || c == '='

/-! ## The card -/

private def cardText (svg : String) : List String :=
  (svg.splitOn "<").filterMap fun piece =>
    let t := trim (unescape ((after piece ">").getD ""))
    if t.isEmpty || t == "undefined" || (t.splitOn "{").length > 1 then none else some t

private def cardImages (svg : String) : List String :=
  ((svg.splitOn "href=\"data:image/jpg;base64,").drop 1).filterMap fun piece =>
    let b := upTo piece "\""
    if !b.isEmpty && isBase64 b then some s!"data:image/jpeg;base64,{b}" else none

structure Card where
  name : Option String := none
  avatar : Option String := none
  games : List Game := []

def parseCard (svg : String) : Card :=
  let texts := cardText svg
  let rec pairs : List String → List (String × Float)
    | a :: b :: rest =>
      match (if b.endsWith " hours" then parseNumber (upTo b " hours") else none) with
      | some h => (a, h) :: pairs rest
      | none => pairs (b :: rest)
    | _ => []
  let found := pairs texts
  let images := cardImages svg
  -- The avatar comes first, then one icon per game.
  let icons := if images.length == found.length + 1 then (images.drop 1).map some else found.map fun _ => none
  let name := (texts.zip (texts.drop 1)).findSome? fun (a, b) => if b.startsWith "Recently played" then some a else none
  { name := name.orElse fun _ => texts.head?
    avatar := if images.length == found.length + 1 then images.head? else none
    games := (found.zip icons).map fun ((n, h), i) => { name := n, hours := h, icon := i } }

/-! ## The profile page -/

private def count (page label : String) : Option Nat := do
  let rest ← after page s!"count_link_label\">{label}</span>"
  let n ← between rest "profile_count_link_total\">" "<"
  (trim (n.replace "," "")).toNat?

def parseRecent (page : String) : List Game :=
  ((page.splitOn "class=\"recent_game\"").drop 1).filterMap fun blk => do
    let name := trim (unescape (stripTags (← between blk "class=\"game_name\">" "</div>")))
    let details ← between blk "game_info_details\">" "</div>"
    let hours ← parseNumber (upTo (trim details) " hrs")
    let last := (after details "last played on ").map (trim ∘ (upTo · "<"))
    let appid := (between blk "steamcommunity.com/app/" "\"").filter (·.all Char.isDigit)
    let ach := (between blk "game_info_achievement_summary\">" "</span>").bind fun a => do
      let t := trim (stripTags a)
      match (upTo t " Achievements").splitOn " / " with
      | [x, y] => pure ((← (trim x).toNat?), (← (trim y).toNat?))
      | _ => none
    if name.isEmpty then none else pure { name, hours, appid, lastPlayed := last, achievements := ach }

/-- The capsule image URL for a recent game, if it is on Steam's CDN. -/
def capsuleUrl (page appid : String) : Option String := do
  let blk ← after page s!"steamcommunity.com/app/{appid}\"><img class=\"game_capsule\" src=\""
  let url := upTo blk "\""
  if url.startsWith "https://shared.fastly.steamstatic.com/" || url.startsWith "https://cdn.fastly.steamstatic.com/" ||
     url.startsWith "https://shared.akamai.steamstatic.com/" then some url else none

def merge (card : Card) (recent : List Game) : List Game :=
  let floor := (card.games.map (·.hours)).foldl min (if card.games.isEmpty then 0 else 1e9)
  let extra := recent.filter fun g => g.hours ≥ floor && !(card.games.any (·.name == g.name))
  let withAppids := card.games.map fun g => match recent.find? (·.name == g.name) with
    | some r => { g with appid := r.appid }
    | none => g
  ((withAppids ++ extra).mergeSort fun a b => a.hours ≥ b.hours).take 10

def parse (card : Card) (page : Option String) : Option Profile :=
  let recent := (page.map parseRecent).getD []
  let p : Profile := {
    name := card.name, avatar := card.avatar
    level := page.bind fun pg => (between (upTo ((after pg "persona_level").getD "") "</a>") "friendPlayerLevelNum\">" "<").bind (·.toNat?)
    games := page.bind (count · "Games")
    badges := page.bind (count · "Badges")
    recentHours := page.bind fun pg => (pg.splitOn " hours past 2 weeks").head?.bind fun pre =>
      if (pg.splitOn " hours past 2 weeks").length < 2 then none
      else parseNumber ((pre.splitOn ">").getLast?.getD "")
    top := merge card recent
    recent := recent.take 3
  }
  if p.top.isEmpty && p.recent.isEmpty && p.level.isNone then none else some p

def profileUrl (who : String) : String :=
  if who.all Char.isDigit then s!"https://steamcommunity.com/profiles/{who}/" else s!"https://steamcommunity.com/id/{who}/"

/-- Read the cached card and profile page. -/
def load (dir : System.FilePath) : IO (Option Profile) := do
  let read := fun (f : String) => do
    let path := dir / f
    if ← path.pathExists then return some (← IO.FS.readFile path) else return none
  let card := ((← read "card.svg").map parseCard).getD {}
  return parse card (← read "profile.html")

end Site.Steam
