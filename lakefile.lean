import Lake
open Lake DSL

/-! The site generator: `lake exe site` writes the whole website to `dist/`. -/

package site

lean_lib Site where
  roots := #[`Site]

@[default_target]
lean_exe site where
  root := `Main
