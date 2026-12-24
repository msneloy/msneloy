import Site.Profile
import Site.Data
import Site.Page
import Site.Steam

/-!
# The files around the page

`robots.txt`, `sitemap.xml`, the host's `_headers`, and `llms.txt`: a short
plain-text profile in the shape AI assistants look for (llmstxt.org), so a
chatbot asked about this person reads facts instead of guessing.
-/

namespace Site.Meta
open Site.Data

def robots : String :=
  s!"User-agent: *\nAllow: /\n\nSitemap: {profile.siteUrl}sitemap.xml\n"

def sitemap (buildDate : String) : String :=
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ++
  "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n" ++
  s!"  <url>\n    <loc>{Site.Html.escape profile.siteUrl}</loc>\n" ++
  (if buildDate.isEmpty then "" else s!"    <lastmod>{buildDate}</lastmod>\n") ++ "  </url>\n" ++
  "</urlset>\n"

/-- The page loads only its own script and Cloudflare's analytics beacon, so
the policy can name them and allow nothing else. -/
def contentSecurityPolicy : String :=
  "; ".intercalate [
    "default-src 'self'",
    "script-src 'self' https://static.cloudflareinsights.com",
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data:",
    "connect-src 'self' https://wakatime.com https://cloudflareinsights.com",
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "frame-ancestors 'none'"
  ]

def headers : String :=
  "/*\n" ++
  s!"  Content-Security-Policy: {contentSecurityPolicy}\n" ++
  "  Strict-Transport-Security: max-age=31536000; includeSubDomains\n" ++
  "  X-Content-Type-Options: nosniff\n" ++
  "  Referrer-Policy: strict-origin-when-cross-origin\n" ++
  "  X-Frame-Options: DENY\n" ++
  "  Permissions-Policy: camera=(), microphone=(), geolocation=()\n" ++
  "/llms.txt\n  Content-Type: text/plain; charset=utf-8\n"

private def bullets (items : List Item) (limit : Nat) : String :=
  String.join ((items.take limit).map fun it => s!"- {it.name}: {duration it.seconds}\n")

def llms (s? : Option Stats) (steam? : Option Site.Steam.Profile := none) : String :=
  let about := if profile.bio.isEmpty then profile.description else profile.bio
  let place := if profile.location.isEmpty then "" else s!"- Location: {profile.location}\n"
  let skills := if profile.skills.isEmpty then "" else s!"- Skills: {", ".intercalate profile.skills}\n"
  let others := String.join (profile.otherProfiles.map fun (label, url) => s!"- [{label}]({url})\n")
  let gaming := match steam? with
    | none => ""
    | some p =>
      let lvl := (p.level.map (s!" Steam level {·}.")).getD ""
      "\n## Gaming (Steam)\n\n" ++ s!"Profile: {Site.Steam.profileUrl profile.steam}.{lvl}\n\n" ++
      (if p.top.isEmpty then "" else "Most played:\n\n" ++ String.join (p.top.map fun g => s!"- {g.name}: {Site.Page.gameHours g.hours}\n"))
  let activity := match s? with
    | none => ""
    | some s =>
      s!"\n## Coding activity\n\nTracked with WakaTime from {longDate s.start} to {longDate s.end}: " ++
      s!"{wholeHours s.totalSeconds} hours in total, " ++
      s!"{duration s.dailyAverageSeconds} on an average active day.\n\n" ++
      "Most-used languages and frameworks:\n\n" ++ bullets s.languages 12 ++
      "\nEditors:\n\n" ++ bullets s.editors 8 ++
      "\nOperating systems:\n\n" ++ bullets s.systems 5
  s!"# {profile.name}\n\n> {about}\n\n" ++
  s!"## Profile\n\n- Name: {profile.name}\n- Role: {profile.title}\n" ++ place ++ skills ++
  s!"\n## Contact and links\n\n- Website: {profile.siteUrl}\n- Email: {profile.email}\n" ++
  s!"- [GitHub]({profile.githubUrl})\n" ++ others ++ activity ++ gaming

end Site.Meta
