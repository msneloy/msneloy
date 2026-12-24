/-!
# Stylesheet

The dashboard is drawn for a 1920×1080 frame and scaled to fill any screen:
lengths in the rules are written in `u`, where `1u` is one pixel of that frame,
and `scale` compiles each `12u` into `calc(12*var(--u))`, with `--u` worked out
from the viewport. So the whole console grows and shrinks as one, the way a
fixed instrument panel would, instead of reflowing.

The colour tokens are Lean values written out as custom properties; the rules
read them only through `var()`. Item colours are logo colours, so `--tone`
pulls each into one readable lightness band (in oklch, keeping the hue), and a
logo and its bar share it.
-/

namespace Site.Style

structure Theme where
  bg : String
  panel : String
  panelTop : String
  line : String
  lineBright : String
  grid : String
  ink : String
  strong : String
  muted : String
  dim : String
  accent : String
  accentDeep : String
  cyan : String
  amber : String
  good : String

/-- Hull-dark neutrals, the red signal colour, cyan for data, amber for alerts. -/
def console : Theme where
  bg := "#05080c"
  panel := "#0a0f15"
  panelTop := "#0d141c"
  line := "#1a2531"
  lineBright := "#2a3a4a"
  grid := "#0f1821"
  ink := "#d8e1e7"
  strong := "#f2f6f8"
  muted := "#8a9aa6"
  dim := "#566572"
  accent := "#e0141e"
  accentDeep := "#8a0303"
  cyan := "#42b9c8"
  amber := "#f0b64a"
  good := "#3fd98b"

def tokens (t : Theme) : String :=
  s!"--bg:{t.bg};--panel:{t.panel};--panel-top:{t.panelTop};--line:{t.line};--line-bright:{t.lineBright};" ++
  s!"--grid:{t.grid};--ink:{t.ink};--strong:{t.strong};--muted:{t.muted};--dim:{t.dim};" ++
  s!"--accent:{t.accent};--accent-deep:{t.accentDeep};--cyan:{t.cyan};--amber:{t.amber};--good:{t.good};" ++
  "--tone-min:0.68;--tone-max:0.80;--chroma-max:0.16;"

/-- Fallback colours for items with no logo and no WakaTime colour. -/
def palette : List String :=
  ["#f04455", "#42b9c8", "#f0b64a", "#9584ef", "#71c98d", "#ed7f55", "#58a4e0", "#e879b0", "#b4d94e", "#aab8c5"]

/-! ## The `u` unit -/

private def isWordChar (c : Char) : Bool := c.isAlphanum || c == '_' || c == '#' || c == '.'

/-- Rewrite every `<number>u` (a number not glued to a word or colour, with the
`u` not starting a word) as `calc(<number>*var(--u))`. A minus sign directly in
front of the number, after a non-word character, is taken into the `calc`.
Works on the reversed output so far, so "the character before" is its head. -/
partial def scaleChars : List Char → List Char → List Char
  | [], out => out.reverse
  | c :: rest, out =>
    let prev := out.head?.getD ' '
    if c.isDigit && !isWordChar prev then
      let digits := (c :: rest).takeWhile (fun d => d.isDigit || d == '.')
      let after := (c :: rest).drop digits.length
      match after with
      | 'u' :: tail =>
        if (tail.head?.map Char.isAlpha).getD false then scaleChars after (digits.reverse ++ out)
        else
          let (out', sign) := match out with
            | '-' :: o => if isWordChar (o.head?.getD ' ') then (out, "") else (o, "-")
            | _ => (out, "")
          let call := s!"calc({sign}{String.ofList digits}*var(--u))"
          scaleChars tail (call.toList.reverse ++ out')
      | _ => scaleChars after (digits.reverse ++ out)
    else scaleChars rest (c :: out)

def scale (css : String) : String := String.ofList (scaleChars css.toList [])

def rules : String := r#"
*,*::before,*::after{box-sizing:border-box}
[hidden]{display:none!important}
html{color-scheme:dark;-webkit-text-size-adjust:100%}
html,body{height:100%;margin:0}
body{overflow:hidden;background:var(--bg);color:var(--ink);font:400 15u/1.4 "Inter","Segoe UI","Noto Sans",system-ui,sans-serif;-webkit-font-smoothing:antialiased}
body::before{content:"";position:fixed;inset:0;pointer-events:none;background-image:linear-gradient(var(--grid) 1px,transparent 1px),linear-gradient(90deg,var(--grid) 1px,transparent 1px);background-size:48u 48u;-webkit-mask:radial-gradient(ellipse at 50% 40%,#000 30%,transparent 85%);mask:radial-gradient(ellipse at 50% 40%,#000 30%,transparent 85%)}
body::after{content:"";position:fixed;inset:0;pointer-events:none;z-index:9;background:repeating-linear-gradient(transparent 0 2px,#00000038 2px 3px),radial-gradient(ellipse at 50% 50%,transparent 60%,#000000a0);mix-blend-mode:multiply}
a{color:inherit;text-decoration:none}
h1,h2,h3,p{margin:0;font-weight:inherit;font-size:inherit}
ol,ul{margin:0;padding:0;list-style:none}
button{font:inherit;color:inherit}
:focus-visible{outline:1px solid var(--accent);outline-offset:2u}
.mono,.kicker,.label,.meta,.value,.num{font-family:"JetBrains Mono","SF Mono",ui-monospace,Menlo,Consolas,monospace;font-variant-numeric:tabular-nums}

[style*="--c"]{--tone:var(--c)}
@supports (color:oklch(from red l c h)){
  [style*="--c"]{--tone:oklch(from var(--c) clamp(var(--tone-min),l,var(--tone-max)) min(c,var(--chroma-max)) h)}
}

/* The frame: 16:9, filling the screen */
.deck{position:relative;z-index:1;display:grid;grid-template-rows:76u minmax(0,1fr) 30u;gap:14u;width:min(100vw,calc(100vh * 16 / 9));height:100vh;margin:0 auto;padding:18u 22u 14u}
/* A blood-red frame round the whole console, pulsing slowly like a heartbeat. */
.deck::before{content:"";position:absolute;inset:6u;pointer-events:none;border:1px solid var(--accent);box-shadow:0 0 8u color-mix(in srgb,var(--accent) 50%,transparent);animation:pulse-frame 4s ease-in-out infinite}
@keyframes pulse-frame{0%,100%{border-color:var(--accent-deep);box-shadow:0 0 2u color-mix(in srgb,var(--accent) 25%,transparent),inset 0 0 2u color-mix(in srgb,var(--accent) 12%,transparent)}50%{border-color:var(--accent);box-shadow:0 0 16u color-mix(in srgb,var(--accent) 70%,transparent),inset 0 0 10u color-mix(in srgb,var(--accent) 35%,transparent)}}

/* Bridge: identity, link, clock */
.bridge{display:grid;grid-template-columns:auto minmax(0,1fr) auto auto;align-items:center;gap:26u;padding-bottom:14u;border-bottom:1px solid var(--line);position:relative;animation:fade-in .6s both}
.bridge::after{content:"";position:absolute;left:0;bottom:-1px;width:220u;height:2px;background:var(--accent);box-shadow:0 0 12u var(--accent)}
.ident h1{font-size:30u;line-height:1;font-weight:600;letter-spacing:.08em;text-transform:uppercase;color:var(--strong);white-space:nowrap}
.ident h1 span{color:var(--accent)}
.ident .role{margin-top:7u;font-size:13u;letter-spacing:.22em;text-transform:uppercase;color:var(--accent)}
.bridge .comms{display:flex;gap:8u}
.bridge .comms a{display:grid;place-items:center;width:36u;height:36u;border:1px solid var(--line-bright);color:var(--muted);transition:border-color .15s,background .15s,color .15s}
.bridge .comms svg{width:17u;height:17u;fill:none;stroke:currentColor;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}
.bridge .comms a:hover,.bridge .comms a:focus-visible{border-color:var(--accent);background:#e0141e14;color:var(--strong)}
/* The headline numbers, between the name and the contacts */
.summary{display:flex;justify-content:center;align-items:center;gap:26u;min-width:0}
.summary .readout{padding:0 0 0 16u;border:0;border-left:1px solid var(--line);white-space:nowrap}
.summary .label{font-size:11u}
.summary .readout .big{margin-top:5u;font-size:22u}
.summary .readout .sub{margin-top:5u;font-size:11u}
.summary .readout.total{padding-left:0;border-left:0}
.summary .readout.total .big{font-size:26u;text-shadow:0 0 18u #e0141e40}
.summary .readout.total .big small{font-size:14u;margin-left:3u}
.helm{display:flex;align-items:center;gap:22u}
.helm .sort{display:inline-flex;align-items:center;gap:10u;padding-right:22u;border-right:1px solid var(--line)}
.helm .sort button{padding:6u 12u;border:1px solid var(--line-bright);background:none;font:500 13u/1 "JetBrains Mono",ui-monospace,monospace;letter-spacing:.14em;text-transform:uppercase;color:var(--muted);cursor:pointer}
.helm .sort button+button{margin-left:-11u}
.helm .sort button[aria-pressed="true"]{background:var(--accent);border-color:var(--accent);color:#fff}
.clock{text-align:right}
.clock .time{display:block;font-size:30u;line-height:1;font-weight:300;letter-spacing:.04em;color:var(--strong)}
.clock .label{display:block;margin-top:5u}
.status{display:inline-flex;align-items:center;gap:8u;padding:7u 12u;border:1px solid var(--line-bright);font-size:13u;letter-spacing:.16em;text-transform:uppercase;color:var(--muted)}
.status i{width:8u;height:8u;border-radius:50%;background:var(--dim)}
.status[data-state="live"]{color:var(--good);border-color:#3fd98b55}
.status[data-state="live"] i{background:var(--good);box-shadow:0 0 8u var(--good);animation:blink 2s ease-in-out infinite}
.status[data-state="syncing"]{color:var(--amber)}
.status[data-state="syncing"] i{background:var(--amber)}
.status[data-state="offline"]{color:var(--accent)}
.status[data-state="offline"] i{background:var(--accent)}
.btn{display:inline-flex;align-items:center;gap:8u;padding:7u 14u;border:1px solid var(--line-bright);background:var(--panel);font:500 13u/1.2 "JetBrains Mono",ui-monospace,monospace;letter-spacing:.16em;text-transform:uppercase;cursor:pointer;transition:border-color .15s,color .15s,background .15s}
.btn:hover{border-color:var(--accent);color:var(--strong);background:#e0141e1a}
.btn:disabled{opacity:.6;cursor:progress}
.btn svg{width:14u;height:14u;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.btn[aria-busy="true"] svg{animation:spin 1s linear infinite}

/* Panels: a thin red frame */
.bay{display:grid;grid-template-columns:20fr 23fr 25fr 32fr;grid-template-rows:minmax(0,1fr) auto auto;gap:14u;min-height:0}
.panel{position:relative;display:flex;flex-direction:column;min-height:0;min-width:0;padding:14u 18u 16u;background:linear-gradient(180deg,var(--panel-top),var(--panel));border:1px solid color-mix(in srgb,var(--accent) 65%,var(--line));animation:boot .7s cubic-bezier(.2,.8,.2,1) calc(var(--i,0) * 110ms + 150ms) both;isolation:isolate}
.panel-head{display:flex;align-items:center;gap:12u;padding-bottom:10u;margin-bottom:14u;border-bottom:1px solid var(--line)}
.kicker{white-space:nowrap;font-size:13u;color:var(--accent);letter-spacing:.12em}
.panel-head h2{font:600 14u/1.2 "JetBrains Mono",ui-monospace,monospace;letter-spacing:.16em;text-transform:uppercase;color:var(--strong);white-space:nowrap}
.meta{margin-left:auto;font-size:12u;letter-spacing:.14em;text-transform:uppercase;color:var(--dim);white-space:nowrap}
.label{font-size:12u;letter-spacing:.18em;text-transform:uppercase;color:var(--dim)}
.body{flex:1;min-height:0;position:relative}
.alert{padding:8u 12u;border:1px solid var(--accent);background:#e0141e1f;color:var(--strong);font:13u/1.4 "JetBrains Mono",ui-monospace,monospace;letter-spacing:.06em}

.logo{flex:none;width:16u;height:16u;color:var(--tone,var(--muted));fill:currentColor}
.initials{display:inline-grid;place-items:center;flex:none;width:16u;height:16u;background:color-mix(in srgb,var(--tone) 24%,transparent);color:var(--tone);font:700 8u/1 "JetBrains Mono",ui-monospace,monospace}

.leftcol{grid-column:1;grid-row:1;display:flex;flex-direction:column;gap:14u;min-height:0}
.bay.no-steam{grid-template-rows:auto auto minmax(0,1fr)}
.readout{padding:10u 0;border-bottom:1px solid var(--line)}
.readout .big{display:block;margin-top:6u;font-size:26u;line-height:1;font-weight:300;color:var(--strong);font-variant-numeric:tabular-nums}
.readout .sub{display:block;margin-top:6u;font:12u/1.3 "JetBrains Mono",ui-monospace,monospace;letter-spacing:.06em;color:var(--muted);text-transform:uppercase}
.readout.total .big{font-size:50u;letter-spacing:-.01em;text-shadow:0 0 24u #e0141e40}
.readout.total .big small{font-size:20u;margin-left:6u;color:var(--accent);font-weight:500}
.meter{position:relative;height:6u;margin-top:10u;background:var(--line)}
.meter span{position:absolute;inset:0 auto 0 0;width:var(--w);background:linear-gradient(90deg,var(--accent-deep),var(--accent));box-shadow:0 0 10u #e0141e80;transform-origin:left;animation:grow-x 1.2s cubic-bezier(.2,.8,.2,1) .8s both}
.meter::after{content:"";position:absolute;inset:0;background:repeating-linear-gradient(90deg,transparent 0 9u,var(--panel) 9u 10u)}
.feeds{display:flex;gap:14u;margin:0;padding:0}
.feeds li{display:flex;align-items:center;gap:6u}
.feeds b{font-weight:500;color:var(--dim)}
.feeds b::before{content:"";display:inline-block;width:6u;height:6u;margin-right:6u;border-radius:50%;background:var(--dim);vertical-align:1u}
.feeds li[data-state="ok"] b{color:var(--good)}
.feeds li[data-state="ok"] b::before{background:var(--good);box-shadow:0 0 6u var(--good)}
.feeds li[data-state="cached"] b::before{background:var(--amber)}
.feeds li[data-state="wait"] b::before{background:var(--amber);animation:blink .6s steps(1) infinite}
.feeds li[data-state="fail"] b{color:var(--accent)}
.feeds li[data-state="fail"] b::before{background:var(--accent)}
.bio{margin-top:12u;font-size:14u;color:var(--muted)}

/* Steam */
.steam{flex:1;--i:5}
.steam .body{display:flex;flex-direction:column;gap:5u;min-height:0}
.steam .body>*{flex-shrink:0}
.steam-id{display:grid;grid-template-columns:44u minmax(0,1fr) auto;gap:12u;align-items:center;padding-bottom:10u;border-bottom:1px solid var(--line)}
.avatar{display:block;width:44u;height:44u;border:1px solid var(--line-bright)}
.persona{font-size:15u;font-weight:600;color:var(--strong)}
.persona span{color:var(--dim);font-size:12u}
.persona:hover{color:var(--accent)}
.steam-id .label{margin-top:4u;font-size:10u;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.fortnight{text-align:right}
.fortnight .big{display:block;font-size:22u;line-height:1;font-weight:300;color:var(--strong)}
.fortnight .label{display:block;margin-top:4u;font-size:10u}
.games{display:grid;gap:2u}
.games li{display:grid;grid-template-columns:18u 16u minmax(0,1fr) auto;align-items:center;column-gap:8u;row-gap:2u;padding:0 0 2u;animation:fade-in .4s calc(var(--i) * 50ms + 700ms) both}
.games .rank{font:500 11u/1 "JetBrains Mono",ui-monospace,monospace;color:var(--dim)}
.games li:first-child .rank{color:#66c0f4}
.games .name{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;font-size:13u}
.games .track{grid-column:3 / -1;position:relative;height:3u;background:var(--line);overflow:hidden}
.games .fill{position:absolute;inset:0 auto 0 0;width:var(--w);background:#66c0f4;box-shadow:0 0 6u #66c0f480;transform-origin:left;animation:grow-x .9s cubic-bezier(.2,.8,.2,1) calc(var(--i) * 60ms + 700ms) both}
.games .value{font-size:12u;color:var(--muted)}
.gicon{display:block;width:16u;height:16u}
.recent{display:grid;gap:5u}
.recent li{display:grid;grid-template-columns:92u minmax(0,1fr) auto;gap:10u;align-items:center}
.capsule{display:block;width:92u;height:34u;object-fit:cover;border:1px solid var(--line);background:var(--line)}
.recent .name{font-size:13u;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.recent .label{margin-top:2u;font-size:10u;letter-spacing:.1em}
/* Achievements: a ring that closes as they are earned. */
.ring{position:relative;width:34u;height:34u}
.ring svg{width:100%;height:100%}
.ring circle{fill:none;stroke-width:3.2}
.ring .track{stroke:var(--line)}
.ring .arc{stroke:var(--good);filter:drop-shadow(0 0 1px var(--good));animation:ring-in 1.2s cubic-bezier(.2,.8,.2,1) .9s both}
@keyframes ring-in{from{stroke-dasharray:0 100}}
.ring span{position:absolute;inset:0;display:grid;place-items:center;font-size:8u;color:var(--ink)}

/* 01 Languages: horizontal lollipops under one fixed log axis */
.langs{grid-column:2 / 4;grid-row:1 / 4;--i:1}
/* One line per language: rank, logo, name, a stem out to its hours on the
   axis (--w) with a dot at the end, and the hours. The axis labels sit on
   top in the stem column, and dashed gridlines run down through the rows at
   the same places (--t1, --t2…, set on the body). */
.langs .body{display:flex;flex-direction:column;gap:4u;--cols:24u 16u 132u minmax(0,1fr) 84u}
.bar-axis{flex:none;display:grid;grid-template-columns:var(--cols);column-gap:10u}
.bar-axis .axis{grid-column:4;position:relative;display:block;height:13u;border-bottom:1px solid var(--line)}
.bar-axis .axis span{position:absolute;bottom:3u;left:var(--t);transform:translateX(-50%);font:11u/1 "JetBrains Mono",ui-monospace,monospace;color:var(--dim);white-space:nowrap}
.bar-axis .axis span:first-child{transform:none}
.bar-axis .axis span:last-child{transform:translateX(-100%)}
.lollis{display:grid;grid-template-rows:repeat(var(--rows,44),minmax(0,1fr));flex:1;min-height:0}
.lolli{display:grid;grid-template-columns:var(--cols);column-gap:10u;align-items:center;min-height:0;animation:fade-in .4s calc(var(--i) * 18ms + 500ms) both}
.lolli .rank{font:500 11u/1 "JetBrains Mono",ui-monospace,monospace;color:var(--dim)}
.lolli .name{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;font-size:13u;line-height:1}
.lolli .value{justify-self:end;font-size:12u;line-height:1;color:var(--muted)}
.lolli .track{position:relative;align-self:stretch}
.lolli .track::before{content:"";position:absolute;inset:0;pointer-events:none;
  background:linear-gradient(90deg,var(--line) 0 1px,transparent 0 calc(var(--t2) - 1px),var(--line) 0 var(--t2),transparent 0 calc(var(--t3,200%) - 1px),var(--line) 0 var(--t3,200%),transparent 0 calc(var(--t4,200%) - 1px),var(--line) 0 var(--t4,200%),transparent 0 calc(var(--t5,200%) - 1px),var(--line) 0 var(--t5,200%),transparent 0 calc(var(--t6,200%) - 1px),var(--line) 0 var(--t6,200%),transparent 0);
  -webkit-mask:repeating-linear-gradient(180deg,#000 0 3u,transparent 3u 6u);mask:repeating-linear-gradient(180deg,#000 0 3u,transparent 3u 6u)}
.lolli .fill{position:absolute;left:0;top:50%;height:2u;width:var(--w);transform:translateY(-50%);background:linear-gradient(90deg,color-mix(in srgb,var(--tone) 15%,transparent),var(--tone));animation:grow-w .9s cubic-bezier(.2,.8,.2,1) calc(var(--i) * 18ms + 550ms) both}
.lolli .fill::after{content:"";position:absolute;right:0;top:50%;width:9u;height:9u;border-radius:50%;transform:translate(50%,-50%);background:var(--tone);box-shadow:0 0 0 3u color-mix(in srgb,var(--tone) 22%,transparent),0 0 12u color-mix(in srgb,var(--tone) 60%,transparent)}
@keyframes grow-w{from{width:0}}
.lolli:hover .name{color:var(--strong)}
.lolli:hover .rank{color:var(--accent)}
.lolli:hover .fill::after{width:13u;height:13u}
.meta.scale{margin-left:14u}

/* 02 Editors: vertical bars on a log axis */
.editors{grid-column:4;grid-row:1 / 4;--i:2}
/* Each editor's hours on the log axis (--w) as a column, the hours above it
   and the logo below; the gridlines (--y) share the scale. */
.editors .body{display:flex;flex-direction:column}
.chart{position:relative;flex:1;min-height:0;--axis:44u;--head:14u;--foot:30u}
.columns{position:absolute;inset:0 0 0 var(--axis);display:grid;grid-template-columns:repeat(var(--n,20),minmax(0,1fr));column-gap:6u}
.col{position:relative;display:grid;grid-template-rows:minmax(0,1fr) var(--foot);justify-items:center;min-width:0;animation:fade-in .4s calc(var(--i) * 30ms + 450ms) both}
.col .plot{position:relative;width:100%;margin-top:var(--head)}
.col .bar{position:absolute;left:10%;right:10%;bottom:0;height:var(--w);overflow:hidden;background:linear-gradient(0deg,color-mix(in srgb,var(--tone) 25%,transparent),var(--tone));box-shadow:0 0 12u color-mix(in srgb,var(--tone) 40%,transparent);transform-origin:bottom;animation:grow-y .9s cubic-bezier(.2,.8,.2,1) calc(var(--i) * 30ms + 550ms) both}
.col .bar::after{content:"";position:absolute;inset:0;background:linear-gradient(0deg,transparent,#ffffffa0,transparent);transform:translateY(100%);animation:glint-y 8s ease-in-out calc(var(--i) * 90ms + 2.5s) infinite}
@keyframes glint-y{0%,75%{transform:translateY(100%)}100%{transform:translateY(-100%)}}
@keyframes grow-y{from{transform:scaleY(0)}}
.col .logo,.col .initials{align-self:center;width:18u;height:18u}
.col .initials{font-size:8u}
.col .name{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
.col:hover .bar{filter:brightness(1.25)}
.col:hover::after{content:attr(title);position:absolute;bottom:calc(var(--foot) + 4u);left:50%;transform:translateX(-50%);z-index:2;padding:4u 8u;background:var(--panel-top);border:1px solid var(--tone);font:12u/1.3 "JetBrains Mono",ui-monospace,monospace;color:var(--strong);white-space:nowrap;pointer-events:none}
.legend.ed-legend{flex:none;grid-template-columns:repeat(2,minmax(0,1fr));column-gap:18u;row-gap:3u;margin-top:10u;padding-top:10u;border-top:1px solid var(--line)}
.legend.ed-legend li{grid-template-columns:16u minmax(0,1fr) auto;gap:8u;font-size:13u}
.legend.ed-legend .logo,.ed-legend .initials{width:16u;height:16u}
.legend.ed-legend .initials{font-size:7u}
.vticks{position:absolute;top:var(--head);bottom:var(--foot);left:0;right:0;pointer-events:none}
.vticks li{position:absolute;left:var(--axis);right:0;bottom:var(--y);border-top:1px dashed var(--line)}
.vticks li span{position:absolute;right:calc(100% + 6u);top:0;transform:translateY(-50%);font:11u/1 "JetBrains Mono",ui-monospace,monospace;color:var(--dim)}

/* 03 Operating systems */
.systems{grid-column:1;grid-row:2;--i:3}
.systems .body{display:grid;grid-template-columns:auto minmax(0,1fr);align-items:center;gap:20u}
.systems .legend{gap:2u}
.systems .legend li{font-size:15u}
.systems .legend .value{font-size:14u}
/* The waffle: 100 squares, 10 by 10, each item's run in its colour. */
.waffle{display:grid;grid-template-columns:repeat(10,1fr);grid-template-rows:repeat(10,1fr);gap:3u;width:112u;aspect-ratio:1}
/* The squares are windows onto one colour strip (--seq: the 100 colours in
   order, then the first again). It slides on one square a second, smoothly:
   --shift runs 0 to 100 and each square shows the strip at its place
   (--i) minus --shift, so colours flow forward and the last wraps round. */
@property --shift{syntax:"<number>";inherits:true;initial-value:0}
.waffle{animation:waffle-flow 100s linear infinite}
@keyframes waffle-flow{to{--shift:100}}
.waffle span{background:var(--seq,var(--line)) no-repeat;background-size:10100% 100%;background-position:calc(mod(var(--i) - var(--shift) + 100, 100) * 1%) 0;animation:square-in .35s cubic-bezier(.2,.8,.2,1) calc(var(--i) * 9ms + 500ms) both}
@keyframes square-in{from{opacity:0;transform:scale(.3)}}
.waffle span:hover{filter:brightness(1.3)}
.legend{display:grid;gap:7u;min-width:0;align-content:center}
.legend li{display:grid;grid-template-columns:16u minmax(0,1fr) auto;align-items:center;gap:9u;font-size:14u;animation:fade-in .5s calc(var(--i) * 60ms + 600ms) both}
.legend .name{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.legend .value{font-size:12u;color:var(--muted)}
.swatch{width:10u;height:10u;margin:3u;background:var(--tone);box-shadow:0 0 6u var(--tone)}

/* 05 Categories */
.cats{grid-column:1;grid-row:3;--i:4}
.cats .body{display:grid;grid-template-columns:6u minmax(0,1fr);gap:18u}
/* A stacked bar standing upright: each category's share of the time as a
   slice of its height (--w), the legend beside it. */
/* The bar loops downward: every slice slides down by the bar's height
   (100cqh) and a shadow copy one height above it fills in from the top, so
   the bottom slice spills round to the top without a seam. */
.stack{position:relative;display:flex;flex-direction:column;background:var(--line);overflow:hidden;container-type:size}
.stack span{flex:none;height:var(--w);background:var(--tone);box-shadow:0 -2px 0 var(--panel),0 -100cqh 0 var(--tone),0 calc(-100cqh - 2px) 0 var(--panel);
  animation:fade-in .6s calc(var(--i) * 70ms + 600ms) both,stack-loop 120s linear 1.5s infinite}
@keyframes stack-loop{from{translate:0 0}to{translate:0 100cqh}}
.cats .legend{gap:1u;align-content:space-between}
.cats .legend li{font-size:13u}

/* Status strip */
.strip{display:flex;align-items:center;gap:18u;padding-top:8u;border-top:1px solid var(--line);font:12u/1 "JetBrains Mono",ui-monospace,monospace;letter-spacing:.14em;text-transform:uppercase;color:var(--dim);white-space:nowrap;overflow:hidden;animation:fade-in .6s .9s both}
.strip b{font-weight:500;color:var(--muted)}
.strip .end{margin-left:auto}
.strip a:hover{color:var(--strong)}
.strip i{display:inline-block;width:6u;height:6u;margin-right:8u;background:var(--accent);vertical-align:middle;animation:blink 1.4s steps(1) infinite}

/* Odometer */
.odo{display:inline-flex;overflow:hidden;line-height:1;height:1em;vertical-align:bottom}
.digit{display:inline-block;height:1em;overflow:hidden}
.reel{display:flex;flex-direction:column;animation:roll 2s cubic-bezier(.16,.84,.3,1) calc(var(--p,0) * 90ms + 600ms) both}
.reel span{height:1em;line-height:1}


@keyframes fade-in{from{opacity:0}}
@keyframes boot{0%{opacity:0;clip-path:inset(0 0 100% 0)}60%{opacity:1}100%{clip-path:inset(0 0 0 0)}}
@keyframes grow-x{from{transform:scaleX(0)}}
@keyframes roll{from{transform:translateY(0)}}
@keyframes glint{0%,75%{transform:translateX(-100%)}100%{transform:translateX(100%)}}
@keyframes rise{to{background-position:0 -520u,20u -830u}}
@keyframes spin{to{transform:rotate(360deg)}}
@keyframes blink{50%{opacity:.25}}
@keyframes pop{from{transform:scale(0)}}
@keyframes ping{0%{box-shadow:0 0 0 0 var(--tone)}60%,100%{box-shadow:0 0 0 7u transparent}}


/* Portrait screens and phones: one column that scrolls */
@media (max-aspect-ratio:1/1),(max-width:900px){
  :root{--u:min(calc(100vw / 430),1.3px)}
  body{overflow:auto}
  .deck{width:100%;height:auto;grid-template-rows:auto auto auto;padding:18u 18u 14u}
  .bridge{grid-template-columns:minmax(0,1fr)}
  .ident h1{font-size:24u;white-space:normal}
  .bridge .comms{flex-wrap:wrap;justify-content:flex-start}
  .helm{justify-content:flex-start}
  .helm .clock{display:none}
  .helm{flex-wrap:wrap;justify-content:flex-end;gap:10u}
  .helm .sort{padding-right:0;border:0}
  .bay{grid-template-columns:minmax(0,1fr);grid-template-rows:none}
  .leftcol,.langs,.editors,.systems,.cats{grid-column:1;grid-row:auto}
  .chart{flex:none;height:360u}
  .lollis{grid-template-rows:none;row-gap:8u}
  .langs .body{--cols:22u 16u 96u minmax(0,1fr) 72u}
  .summary{flex-wrap:wrap;justify-content:flex-start;gap:14u 22u}
  .summary .readout,.summary .readout.total{padding-left:0;border-left:0}
  .waffle{width:min(100%,240u);height:auto;max-height:none}
  .panel-head{flex-wrap:wrap}
  .langs .meta{margin-left:auto}
  .strip{flex-wrap:wrap;white-space:normal;gap:8u 18u}
}
@media (prefers-reduced-motion:reduce){
  *,*::before,*::after{animation:none!important;transition:none!important}
}
"#

/-- The whole stylesheet: the unit, the tokens, then the rules. -/
def stylesheet : String :=
  s!":root\{--u:min(calc(100vw / 1920),calc(100vh / 1080));{tokens console}}" ++ scale rules

end Site.Style
