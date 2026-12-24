import Lean.Data.Json
import Site.Icons

/-!
# Finding logos

`Site/Icons.lean` holds logos chosen by hand. A language, editor or operating
system that it does not cover is looked up here, at build time, in two open
icon libraries at pinned versions:

* Simple Icons (CC0): one-colour brand marks, matched by title, alias or slug;
* Devicon (MIT): programming-language logos, matched by name or alternative
  name, used when Simple Icons has nothing.

What was found, and what was looked up and not found, is written to
`icons.lock.json`, which is committed. The site and the README chart script
both read it, so they always show the same logo, a bad match is fixed by
editing one line there, and nothing is looked up twice. A name nobody has a
logo for keeps the initials badge.

Downloaded markup is checked before it is used: only plain shape elements and
presentation attributes pass, so a logo can never carry a script or a link.
-/

namespace Site.IconFinder
open Lean Site.Icons

def simpleIconsVersion : String := "16.41.0"
def deviconVersion : String := "2.18.0"

def lockPath : System.FilePath := "icons.lock.json"

/-- Generic words that would match an unrelated brand ("Text" is a company),
and the site's own placeholder names. Never looked up. -/
def neverLookUp : List String :=
  ["text", "other", "unknown", "binary", "image (svg)", "image (png)", "ghost mode", "unmapped runtime",
   "unknown editor", "unknown os", "browser", "terminal", "brainfuck"]

inductive Kind | language | editor | system
  deriving BEq, Inhabited, Repr

def Kind.key : Kind → String
  | .language => "languages" | .editor => "editors" | .system => "systems"

def Kind.all : List Kind := [.language, .editor, .system]

structure Found where
  kind : Kind
  /-- The name as WakaTime gives it, in lower case. -/
  name : String
  /-- Where the logo came from, such as `simple-icons/zig`. -/
  source : String
  brand : Brand
  deriving Inhabited

structure Lock where
  simpleIcons : String := ""
  devicon : String := ""
  found : List Found := []
  /-- Looked up and not found, so not looked up again at these versions. -/
  missing : List (Kind × String) := []
  deriving Inhabited

/-- The symbol id of a found logo in `icons.svg`. -/
def Found.id (f : Found) : String :=
  let tag := match f.kind with | .language => "l" | .editor => "e" | .system => "o"
  s!"x{tag}-" ++ String.ofList (f.name.toList.map fun c => if c.isAlphanum then c else '-')

def Lock.find? (l : Lock) (kind : Kind) (name : String) : Option Found :=
  l.found.find? fun f => f.kind == kind && f.name == name.toLower

/-! ## The lock file -/

private def brandJson (b : Brand) : List (String × Json) :=
  [("color", toJson b.color), ("viewBox", toJson b.viewBox)] ++
  (if b.path.isEmpty then [] else [("path", toJson b.path)]) ++
  (if b.markup.isEmpty then [] else [("markup", toJson b.markup)])

def Lock.toJson (l : Lock) : Json :=
  let section_ (k : Kind) :=
    let hits := (l.found.filter (·.kind == k)).map fun f =>
      (f.name, Json.mkObj ([("source", Lean.toJson f.source)] ++ brandJson f.brand))
    let misses := (l.missing.filter (·.1 == k)).map fun (_, n) => (n, Json.null)
    Json.mkObj ((hits ++ misses).mergeSort fun a b => a.1 ≤ b.1)
  Json.mkObj ([("simple-icons", Lean.toJson l.simpleIcons), ("devicon", Lean.toJson l.devicon)] ++
    Kind.all.map fun k => (k.key, section_ k))

/-- The lock as text: one logo per line, sorted by name, so it reads and
diffs well and a bad match is a one-line edit. -/
def Lock.render (l : Lock) : String :=
  let entry := fun (f : Found) => (f.name, (Json.mkObj ([("source", Lean.toJson f.source)] ++ brandJson f.brand)).compress)
  let section_ (k : Kind) :=
    let hits : List (String × String) := (l.found.filter fun (f : Found) => f.kind == k).map entry
    let misses : List (String × String) := (l.missing.filter fun (m : Kind × String) => m.1 == k).map fun (_, n) => (n, "null")
    let rows := (hits ++ misses).mergeSort (fun a b => a.1 ≤ b.1)
    let body := ",\n".intercalate (rows.map fun (n, v) => s!"    {(Lean.toJson n).compress}: {v}")
    s!"  \"{k.key}\": " ++ (if rows.isEmpty then "{}" else "{\n" ++ body ++ "\n  }")
  "{\n" ++ s!"  \"simple-icons\": \"{l.simpleIcons}\",\n  \"devicon\": \"{l.devicon}\",\n" ++
    ",\n".intercalate (Kind.all.map section_) ++ "\n}\n"

private def strField (j : Json) (k : String) : String :=
  match j.getObjValAs? String k with | .ok s => s | .error _ => ""

def Lock.ofJson (j : Json) : Lock := Id.run do
  let mut lock : Lock := { simpleIcons := strField j "simple-icons", devicon := strField j "devicon" }
  for k in Kind.all do
    let .ok sec := j.getObjVal? k.key | continue
    let .ok kvs := sec.getObj? | continue
    for (name, v) in kvs.toList do
      if v.isNull then
        lock := { lock with missing := lock.missing ++ [(k, name)] }
      else
        let brand : Brand := { color := strField v "color", viewBox := strField v "viewBox",
                               path := strField v "path", markup := strField v "markup" }
        lock := { lock with found := lock.found ++ [{ kind := k, name, source := strField v "source", brand }] }
  return lock

def readLock : IO Lock := do
  unless ← lockPath.pathExists do return {}
  match Json.parse (← IO.FS.readFile lockPath) with
  | .ok j => return Lock.ofJson j
  | .error e =>
    IO.eprintln s!"warning: {lockPath} is not valid JSON ({e}); starting a new one"
    return {}

/-! ## Matching names -/

/-- Simple Icons' own slug rule: lower case, a few letters spelled out, then
only `a-z` and digits. -/
def slugOf (title : String) : String :=
  let spelled := title.toLower.toList.flatMap fun c => match c with
    | '+' => "plus".toList | '.' => "dot".toList | '&' => "and".toList
    | 'đ' => ['d'] | 'ħ' => ['h'] | 'ı' => ['i'] | 'ĸ' => ['k'] | 'ŀ' => ['l'] | 'ł' => ['l']
    | 'ß' => ['s', 's'] | 'ŧ' => ['t'] | 'ø' => ['o']
    | c => [c]
  String.ofList (spelled.filter fun c => c.isDigit || ('a' ≤ c && c ≤ 'z'))

/-- A slug match is only trusted when the slug rule loses nothing from the
name: "C#" would otherwise become "c" and take C's logo. -/
def slugSafe (name : String) : Bool :=
  name.all fun c => c.isAlphanum || c == ' ' || c == '.' || c == '+' || c == '&' || c == '-'

private def strings (j : Json) (path : List String) : List String :=
  let rec go (j : Json) : List String → Json
    | [] => j
    | k :: ks => match j.getObjVal? k with | .ok v => go v ks | .error _ => Json.null
  match (go j path).getArr? with
  | .ok arr => arr.toList.filterMap fun v => (v.getStr?).toOption
  | .error _ => []

/-- The Simple Icons slug for `name`, if a brand there is called that. -/
def simpleIconsSlug? (index : Array Json) (name : String) : Option (String × String) :=
  let lower := name.toLower
  index.findSome? fun e =>
    let title := strField e "title"
    let slug := match strField e "slug" with | "" => slugOf title | s => s
    let names := title :: strings e ["aliases", "aka"]
    if names.any (·.toLower == lower) || (slugSafe name && slug == slugOf name) then
      some (slug, strField e "hex")
    else none

/-- The Devicon name and colour for `name`, with the SVG versions it has. -/
def deviconEntry? (index : Array Json) (name : String) : Option (String × String × List String) :=
  let lower := name.toLower
  index.findSome? fun e =>
    let n := strField e "name"
    let names := n :: strings e ["altnames"]
    if names.any (·.toLower == lower) || (slugSafe name && n == slugOf name) then
      some (n, strField e "color", strings e ["versions", "svg"])
    else none

/-! ## Checking downloaded SVG -/

def okElements : List String :=
  ["path", "g", "circle", "ellipse", "rect", "polygon", "polyline", "line"]

def okAttributes : List String :=
  ["d", "fill", "fill-rule", "clip-rule", "fill-opacity", "opacity", "transform", "cx", "cy", "r", "rx", "ry",
   "x", "y", "width", "height", "points", "x1", "y1", "x2", "y2", "stroke", "stroke-width", "stroke-linecap",
   "stroke-linejoin", "stroke-miterlimit", "stroke-opacity", "shape-rendering"]

/-- Every element name in `markup` (after `<` or `</`) and every attribute
name (before `=`). -/
private def names (markup : String) : List String × List String := Id.run do
  let cs := markup.toList.toArray
  let mut els : List String := []
  let mut attrs : List String := []
  let isName := fun (c : Char) => c.isAlphanum || c == '-' || c == ':' || c == '_'
  for i in [0:cs.size] do
    let c := cs[i]!
    if c == '<' then
      let mut j := i + 1
      if j < cs.size && cs[j]! == '/' then j := j + 1
      let mut n := ""
      while j < cs.size && isName cs[j]! do
        n := n.push cs[j]!
        j := j + 1
      els := n.toLower :: els
    else if c == '=' then
      let mut j := i
      let mut n := ""
      while j > 0 && isName cs[j - 1]! do
        n := String.singleton cs[j - 1]! ++ n
        j := j - 1
      attrs := n.toLower :: attrs
  return (els, attrs)

/-- Markup that is only shapes and paint: no scripts, styles, links or
references to anything outside it. -/
def safeMarkup (markup : String) : Bool :=
  let (els, attrs) := names markup
  !markup.isEmpty && els.all okElements.contains && attrs.all okAttributes.contains &&
    (markup.splitOn "url(").length == 1 && (markup.splitOn "&").length == 1

def safePath (d : String) : Bool :=
  !d.isEmpty && d.toList.all fun (c : Char) => c.isDigit || "MmZzLlHhVvCcSsQqTtAaEe,.- ".toList.contains c

private def between (s start stop : String) : Option String :=
  match s.splitOn start with
  | _ :: rest@(_ :: _) => some ((start.intercalate rest).splitOn stop).head!
  | _ => none

/-- The inside of an `<svg>` element and its viewBox. -/
def svgInner (svg : String) : Option (String × String) := do
  let afterOpen ← between svg "<svg" "\u0000"
  let viewBox ← between afterOpen "viewBox=\"" "\""
  let body := (afterOpen.splitOn ">").drop 1
  let inner := (">".intercalate body)
  let parts := inner.splitOn "</svg>"
  let content := "</svg>".intercalate (parts.take (parts.length - 1))
  pure (content.trimAscii.toString, viewBox)

/-! ## Looking up -/

/-- How the build downloads: `url` to `file`, true on success. -/
abbrev Fetch := String → System.FilePath → String → IO Bool

private def readJsonArray (file : System.FilePath) : IO (Array Json) := do
  unless ← file.pathExists do return #[]
  match Json.parse (← IO.FS.readFile file) >>= Json.getArr? with
  | .ok a => return a
  | .error _ => return #[]

private def lookUp (fetch : Fetch) (dir : System.FilePath) (si dv : Array Json) (kind : Kind) (name : String) :
    IO (Option Found) := do
  if let some (slug, hex) := simpleIconsSlug? si name then
    let file := dir / s!"si-{slug}.svg"
    if ← (pure (← file.pathExists)) <||> fetch s!"https://cdn.jsdelivr.net/npm/simple-icons@{simpleIconsVersion}/icons/{slug}.svg" file s!"the {name} logo" then
      let svg ← IO.FS.readFile file
      if let some d := between svg "<path d=\"" "\"" then
        if safePath d then
          return some { kind, name := name.toLower, source := s!"simple-icons/{slug}", brand := { color := s!"#{hex}", path := d } }
  -- Devicon only draws programming tools.
  if kind != .system then
    if let some (dn, color, versions) := deviconEntry? dv name then
      for v in ["original", "plain", "line"].filter versions.contains do
        let file := dir / s!"devicon-{dn}-{v}.svg"
        if ← (pure (← file.pathExists)) <||> fetch s!"https://cdn.jsdelivr.net/gh/devicons/devicon@{deviconVersion}/icons/{dn}/{dn}-{v}.svg" file s!"the {name} logo" then
          if let some (inner, viewBox) := svgInner (← IO.FS.readFile file) then
            if safeMarkup inner then
              let markup := if (inner.splitOn "fill=").length > 1 then inner else s!"<g fill='{color}'>{inner}</g>"
              return some { kind, name := name.toLower, source := s!"devicon/{dn}-{v}", brand := { color, viewBox, markup } }
  return none

/-- Find logos for the names the hand-picked tables do not cover, update the
lock, and return it. With `offline`, nothing is looked up. -/
def resolve (fetch : Fetch) (offline : Bool) (wanted : List (Kind × String)) : IO Lock := do
  let mut lock ← readLock
  let current := lock.simpleIcons == simpleIconsVersion && lock.devicon == deviconVersion
  -- New library versions may know a name the old ones did not.
  let known := fun (k : Kind) (n : String) =>
    (lock.find? k n).isSome || (current && lock.missing.contains (k, n.toLower))
  let todo := wanted.filter fun (k, n) => !neverLookUp.contains n.toLower && !known k n
  let todo := todo.foldl (fun acc x => if acc.contains x then acc else acc ++ [x]) []
  if offline then return lock
  if todo.isEmpty then
    -- Keep the file there even when it has nothing in it yet, so the README
    -- workflow always has one to read and commit.
    unless ← lockPath.pathExists do
      let fresh : Lock := { simpleIcons := simpleIconsVersion, devicon := deviconVersion }
      IO.FS.writeFile lockPath fresh.render
      return fresh
    return lock
  let dir : System.FilePath := ".cache/icons"
  IO.FS.createDirAll dir
  let siFile := dir / s!"simple-icons-{simpleIconsVersion}.json"
  let dvFile := dir / s!"devicon-{deviconVersion}.json"
  unless ← siFile.pathExists do
    discard <| fetch s!"https://cdn.jsdelivr.net/npm/simple-icons@{simpleIconsVersion}/data/simple-icons.json" siFile "the Simple Icons index"
  unless ← dvFile.pathExists do
    discard <| fetch s!"https://cdn.jsdelivr.net/gh/devicons/devicon@{deviconVersion}/devicon.json" dvFile "the Devicon index"
  let si ← readJsonArray siFile
  let dv ← readJsonArray dvFile
  if si.isEmpty && dv.isEmpty then
    IO.eprintln "warning: no icon library index could be read; new names keep their initials"
    return lock
  let mut missing := if current then lock.missing else []
  let mut found := lock.found
  for (k, n) in todo do
    match ← lookUp fetch dir si dv k n with
    | some f =>
      found := found ++ [f]
      missing := missing.filter (· != (k, n.toLower))
      IO.println s!"logo: {n} ← {f.source}"
    | none =>
      unless missing.contains (k, n.toLower) do missing := missing ++ [(k, n.toLower)]
  lock := { simpleIcons := simpleIconsVersion, devicon := deviconVersion, found, missing }
  IO.FS.writeFile lockPath lock.render
  return lock

end Site.IconFinder
