/-!
# Typed HTML

Pages are built as a tree of `Node`s and turned into text by `render`. Text
and attribute values always pass through `escape`, so data can never break out
of the markup: the theorems at the end prove that escaped text contains none
of the characters that could open a tag or end an attribute.
-/

namespace Site.Html

/-- What one character becomes in escaped text. -/
def escapeChar : Char → List Char
  | '<' => "&lt;".toList
  | '>' => "&gt;".toList
  | '&' => "&amp;".toList
  | '"' => "&quot;".toList
  | '\'' => "&#39;".toList
  | c => [c]

/-- Escape a list of characters for use in HTML text or a quoted attribute. -/
def escapeChars (cs : List Char) : List Char := cs.flatMap escapeChar

def escape (s : String) : String := String.ofList (escapeChars s.toList)

/-- An attribute: a name and its (escaped) value. -/
abbrev Attr := String × String

inductive Node where
  /-- An element with attributes and children. -/
  | elem (tag : String) (attrs : List Attr) (children : List Node)
  /-- An element that has no closing tag, like `<meta>` or `<img>`. -/
  | void (tag : String) (attrs : List Attr)
  /-- Text, escaped when rendered. -/
  | text (content : String)
  /-- Markup written into the page as is. Only for trusted, hand-written
      fragments (SVG icon art, JSON-LD built by the generator). -/
  | raw (markup : String)
  deriving Inhabited

def renderAttrs (attrs : List Attr) : String :=
  String.join (attrs.map fun (k, v) => s!" {k}=\"{escape v}\"")

partial def render : Node → String
  | .elem tag attrs children => s!"<{tag}{renderAttrs attrs}>" ++ String.join (children.map render) ++ s!"</{tag}>"
  | .void tag attrs => s!"<{tag}{renderAttrs attrs}>"
  | .text content => escape content
  | .raw markup => markup

/-! ## Builders -/

def el (tag : String) (attrs : List Attr := []) (children : List Node := []) : Node := .elem tag attrs children
def txt (s : String) : Node := .text s

/-! ## The escaping guarantee -/

/-- Characters that may never appear in escaped output: `<` and `>` would open
or close a tag, and the quotes would end an attribute value. -/
def unsafeChars : List Char := ['<', '>', '"', '\'']

theorem escapeChar_safe (c : Char) : ∀ u ∈ unsafeChars, u ∉ escapeChar c := by
  intro u hu
  simp only [unsafeChars, List.mem_cons, List.mem_nil_iff, or_false] at hu
  unfold escapeChar
  -- The four special characters map to entities, which contain none of them;
  -- every other character maps to itself, and the match ruled out those four.
  split <;> rcases hu with rfl | rfl | rfl | rfl <;> simp_all [String.toList] <;>
    first | decide | (intro h; subst h; simp_all)

theorem escapeChars_safe (cs : List Char) : ∀ u ∈ unsafeChars, u ∉ escapeChars cs := by
  intro u hu h
  simp only [escapeChars, List.mem_flatMap] at h
  obtain ⟨c, -, hc⟩ := h
  exact escapeChar_safe c u hu hc

/-- **Escaped text is safe**: whatever goes in, the output of `escape` contains
no `<`, `>`, `"` or `'`. -/
theorem escape_safe (s : String) : ∀ u ∈ unsafeChars, u ∉ (escape s).toList := by
  intro u hu
  simpa [escape] using escapeChars_safe s.toList u hu

end Site.Html
