import Site

/-!
`lake exe site` writes the whole website to `dist/`.

First it fetches the WakaTime share feeds named in `Site/Profile.lean` into
`.cache/wakatime/` with `curl`, so their ids live in one place. A feed that
fails keeps its last cached copy; with no copy at all the page still builds and
`app.js` fills the numbers in live. The build date comes from `SITE_BUILD_DATE`
(set by `build.sh`), falling back to the snapshot's last day.
-/

open Site

def write (path : System.FilePath) (content : String) : IO Unit := do
  if let some dir := path.parent then IO.FS.createDirAll dir
  IO.FS.writeFile path content

def copy (src dst : System.FilePath) : IO Unit := do
  IO.FS.writeBinFile dst (← IO.FS.readBinFile src)

/-- Fetch `url` into `dst`; on any failure leave the cached copy as it was. -/
def fetchTo (url : String) (dst : System.FilePath) (what : String) (timeout := 30) : IO Bool := do
  let tmp := dst.withExtension "part"
  let result ← (IO.Process.output { cmd := "curl", args := #["-fsSL", "-A", "Mozilla/5.0", "--max-time", toString timeout, "-o", tmp.toString, url] }).toBaseIO
  match result with
  | .ok out =>
    if out.exitCode == 0 then
      IO.FS.rename tmp dst
      return true
    IO.eprintln s!"warning: could not fetch {what} (curl exit {out.exitCode}); keeping the cached copy if any"
    if ← tmp.pathExists then IO.FS.removeFile tmp
    return false
  | .error e =>
    IO.eprintln s!"warning: could not run curl for {what}: {e}"
    return false

def main (args : List String) : IO UInt32 := do
  let cache : System.FilePath := ".cache/wakatime"
  IO.FS.createDirAll cache
  unless args.contains "--offline" do
    let w := profile.wakatime
    for (name, id) in [("summary", w.summary), ("languages", w.languages), ("editors", w.editors),
        ("systems", w.systems), ("categories", w.categories)] do
      discard <| fetchTo s!"{w.shareBase}{id}.json" (cache / s!"{name}.json") s!"the {name} feed"
  let out : System.FilePath := "dist"
  if ← out.pathExists then IO.FS.removeDirAll out
  IO.FS.createDirAll out
  let steamDir : System.FilePath := ".cache/steam"
  let who := profile.steam
  if !who.isEmpty then
    IO.FS.createDirAll steamDir
    unless args.contains "--offline" do
      -- The card service waits a few seconds on purpose to spare its API key.
      discard <| fetchTo s!"https://steam-stat.vercel.app/api?profileName={who}" (steamDir / "card.svg") "the Steam card" 60
      discard <| fetchTo s!"{Steam.profileUrl who}?l=english" (steamDir / "profile.html") "the Steam profile"
  let steam ← if who.isEmpty then pure none else Steam.load steamDir
  let page ← do
    if ← (steamDir / "profile.html").pathExists then pure (some (← IO.FS.readFile (steamDir / "profile.html"))) else pure none
  -- Recently played games get their capsule art, saved with the site.
  let steam ← match steam with
    | none => pure none
    | some p => do
      let recent ← p.recent.mapM fun g => do
        let some app := g.appid | return g
        let file := steamDir / s!"{app}.jpg"
        unless args.contains "--offline" do
          if let some url := page.bind (Steam.capsuleUrl · app) then
            discard <| fetchTo url file s!"the capsule for {g.name}"
        return if ← file.pathExists then { g with capsule := some s!"steam/{app}.jpg" } else g
      pure (some { p with recent })
  if let some p := steam then
    IO.println s!"steam: {p.top.length} most played, {p.recent.length} recent"
  let stats ← Data.load cache
  match stats with
  | some s => IO.println s!"snapshot: WakaTime through {s.end}, {s.languages.length} languages, {s.editors.length} editors"
  | none => IO.eprintln "warning: no WakaTime snapshot in .cache/wakatime; the page will load its numbers live"
  -- Logos for names the hand-picked tables do not cover: looked up once in
  -- the pinned icon libraries and kept in icons.lock.json.
  let local_ := fun (k : IconFinder.Kind) (n : String) => match k with
    | .language => (Page.languageLogo? n).isSome
    | .editor => (Page.editorLogo? n).isSome
    | .system => (Page.osLogo? n).isSome
  let wanted : List (IconFinder.Kind × String) := match stats with
    | some s =>
      let tag := fun (k : IconFinder.Kind) (items : List Data.Item) => items.map fun it => (k, it.name)
      (tag .language s.languages ++ tag .editor s.editors ++ tag .system s.systems).filter fun (k, n) => !local_ k n
    | none => []
  let fetchIcon : IconFinder.Fetch := fun url file what => fetchTo url file what
  let lock ← IconFinder.resolve fetchIcon (args.contains "--offline") wanted
  let unmatched := wanted.filter fun (k, n) => (lock.find? k n).isNone
  unless unmatched.isEmpty do
    IO.println s!"no logo (initials shown): {", ".intercalate (unmatched.map (·.2))}"
  let attach := fun (k : IconFinder.Kind) (items : List Data.Item) => items.map fun it =>
    match lock.find? k it.name with
    | some f => { it with logo := some (f.id, f.brand) }
    | none => it
  let stats := stats.map fun s => { s with
    languages := attach .language s.languages, editors := attach .editor s.editors, systems := attach .system s.systems }
  let buildDate := match (← IO.getEnv "SITE_BUILD_DATE") with
    | some d => if d.isEmpty then (stats.map (·.end)).getD "" else d
    | none => (stats.map (·.end)).getD ""
  write (out / "index.html") (Page.page stats steam lock.found buildDate)
  if let some p := steam then
    IO.FS.createDirAll (out / "steam")
    for g in p.recent do
      if let (some app, some _) := (g.appid, g.capsule) then copy (steamDir / s!"{app}.jpg") (out / "steam" / s!"{app}.jpg")
  write (out / "icons.svg") (Page.sprite lock.found)
  write (out / "robots.txt") Meta.robots
  write (out / "sitemap.xml") (Meta.sitemap buildDate)
  write (out / "_headers") Meta.headers
  write (out / "llms.txt") (Meta.llms stats steam)
  copy "web/app.js" (out / "app.js")
  copy ".github/wakatime/social-card.png" (out / "social-card.png")
  IO.println s!"wrote {out}/"
  return 0
