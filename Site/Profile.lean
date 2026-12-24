/-!
# Site data

Everything about the person and the site, as one typed value. A missing or
misspelt field is a compile error, not a broken page. Keep one `field := "value"`
per line: `.github/scripts/render_social_card.py` reads this file too.
-/

namespace Site

structure WakaTimeFeeds where
  shareBase : String
  summary : String
  languages : String
  editors : String
  systems : String
  categories : String

structure Profile where
  name : String
  firstName : String
  lastName : String
  title : String
  /-- One sentence for search results and link previews. -/
  description : String
  /-- A short paragraph about you, shown on the page. Empty hides the section. -/
  bio : String := ""
  /-- Where you are, if you want it public, e.g. "Dhaka, Bangladesh". -/
  location : String := ""
  email : String
  phone : String
  phoneLink : String
  siteUrl : String
  githubUrl : String
  /-- Other profiles (LinkedIn, X, ...): shown as links and listed in the
      structured data so search engines connect them to you. -/
  otherProfiles : List (String × String) := []
  /-- Areas you want to be found for. The top languages from WakaTime are
      added to these automatically. -/
  skills : List String := []
  crewId : String
  /-- Steam vanity name or SteamID64, for the Steam panel. Empty hides it. -/
  steam : String := ""
  themeColor : String
  wakatime : WakaTimeFeeds
  cloudflareAnalyticsToken : String

def profile : Profile where
  name := "Mahadi Sajjad Neloy"
  firstName := "Mahadi Sajjad"
  lastName := "Neloy"
  title := "Systems Engineer"
  description := "Mahadi Sajjad Neloy is a Systems Engineer. Explore his professional profile, engineering work, and contact details."
  email := "mahadi.s.neloy@gmail.com"
  phone := "+880 1945 521324"
  phoneLink := "+8801945521324"
  siteUrl := "https://dashboard.msneloy.workers.dev/"
  githubUrl := "https://github.com/msneloy"
  crewId := "CREW ID / MS-NL-01"
  steam := "msneloy"
  themeColor := "#0d1117"
  wakatime := {
    shareBase := "https://wakatime.com/share/@Sierra117/"
    summary := "ca964aaa-fcd3-4f9b-ad9b-855b90cb5ae4"
    languages := "bb9729ad-9cb3-4d6c-b912-359e136ed48a"
    editors := "7cab5d5a-187a-4687-9e05-db05c975bf68"
    systems := "8bb890bb-0128-4bb0-adaa-def4d63aa689"
    categories := "bdfc68ea-2e02-4fef-8870-5f648645152a"
  }
  cloudflareAnalyticsToken := "5cf91002d2624a9eb6043f059f2977d9"

end Site
