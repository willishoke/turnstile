import Lean
import Turnstile.Schema

/-!
# `tool_args` DSL — STAGE 1 (structure + FromJson generation only)

Goal of this stage: prove we can parse a structure-like command with
doc-comments and optional per-field `where` clauses, and generate a real
`structure … deriving FromJson`. Schema/description/constraint emission comes
in later stages.
-/

namespace Turnstile
open Lean Elab Command

/-- One field: optional doc-comment, `name : type`, optional `where pred`. -/
declare_syntax_cat toolField
syntax (docComment)? ident " : " term (" where " term)? : toolField

-- `many1Indent` makes the field block indentation-sensitive: a dedent (e.g. the
-- next top-level declaration) ends it, so a following doc-comment isn't eaten.
syntax (name := toolArgsCmd) "tool_args " ident " where " many1Indent(toolField) : command

/-- Trim leading/trailing ASCII whitespace (avoids the deprecated `String.trim`). -/
private def trimStr (s : String) : String :=
  let cs := s.toList.dropWhile Char.isWhitespace
  String.ofList (cs.reverse.dropWhile Char.isWhitespace).reverse

@[command_elab toolArgsCmd]
def elabToolArgs : CommandElab := fun stx => do
  match stx with
  | `(tool_args $nameId:ident where $fields:toolField*) => do
    let mut fnames : Array Ident := #[]
    let mut ftypes : Array Term := #[]
    let mut props  : Array Term := #[]
    let mut reqs   : Array Term := #[]
    for f in fields do
      match f with
      | `(toolField| $[$doc:docComment]? $fname:ident : $ftype:term $[where $pred]?) =>
        fnames := fnames.push fname
        ftypes := ftypes.push ftype
        let nameStr := fname.getId.getString!
        -- Annotations merged onto the field's base schema.
        let mut annots : Array Term := #[]
        if let some d := doc then
          annots := annots.push (← `(("description", Json.str $(quote (trimStr (← getDocStringText d))))))
        -- Recognized constraint subset: `n ≤ field` → JSON-Schema `minimum`.
        -- (The full predicate is preserved syntactically for the M3 Validate layer.)
        if let some p := pred then
          if let `($lo ≤ $_hi) := p then
            if let some n := lo.raw.isNatLit? then
              annots := annots.push (← `(("minimum", toJson ($(quote n) : Nat))))
        let schema ← `(ToJsonSchema.mergeObj (@ToJsonSchema.jsonSchema $ftype _) [$annots,*])
        props := props.push (← `(($(quote nameStr), $schema)))
        -- A field is required iff its type is not `Option _`.
        let isOpt := match ftype with | `(Option $_) => true | _ => false
        unless isOpt do
          reqs := reqs.push (← `(Json.str $(quote nameStr)))
      | _ => throwErrorAt f "tool_args: malformed field"
    elabCommand (← `(structure $nameId where $[$fnames:ident : $ftypes:term]* deriving FromJson))
    elabCommand (← `(instance : ToJsonSchema $nameId where
      jsonSchema := Json.mkObj
        [("type", Json.str "object"),
         ("properties", Json.mkObj [$props,*]),
         ("required", Json.arr #[$reqs,*]),
         ("additionalProperties", Json.bool false)]))
  | _ => throwUnsupportedSyntax

end Turnstile
