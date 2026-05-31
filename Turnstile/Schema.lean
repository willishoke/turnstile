import Lean

/-!
# Schema derivation

`ToJsonSchema α` is the JSON-Schema description of a type's wire shape. Primitive
and container instances are hand-written; a `deriving` handler generates the
instance for a structure by recursing into each field's schema and marking the
non-`Option` fields as `required`.

This is the structural half of the boundary — it says what shape an argument
must have. The refinement-typed `Validate` layer (proof-carrying admissibility)
is designed to sit *on top* of this; see ARCHITECTURE.md.
-/

namespace Turnstile
open Lean Elab Command Meta

/-- The JSON-Schema for a type's wire representation. -/
class ToJsonSchema (α : Type u) where
  jsonSchema : Json

namespace ToJsonSchema

instance : ToJsonSchema String := ⟨Json.mkObj [("type", Json.str "string")]⟩
instance : ToJsonSchema Nat    := ⟨Json.mkObj [("type", Json.str "integer")]⟩
instance : ToJsonSchema Int    := ⟨Json.mkObj [("type", Json.str "integer")]⟩
instance : ToJsonSchema Bool   := ⟨Json.mkObj [("type", Json.str "boolean")]⟩
instance : ToJsonSchema Float  := ⟨Json.mkObj [("type", Json.str "number")]⟩
/-- A free-form JSON object passed through opaquely (e.g. a generic program's
    `type_args`). Structural validation stops here; this is a natural M3 site. -/
instance : ToJsonSchema Json    := ⟨Json.mkObj [("type", Json.str "object")]⟩

instance [ToJsonSchema α] : ToJsonSchema (Array α) :=
  ⟨Json.mkObj [("type", Json.str "array"), ("items", @jsonSchema α _)]⟩
instance [ToJsonSchema α] : ToJsonSchema (List α) :=
  ⟨Json.mkObj [("type", Json.str "array"), ("items", @jsonSchema α _)]⟩
/-- An `Option` field carries its inner schema; optionality is expressed by
    omission from the enclosing object's `required` list, not here. -/
instance [ToJsonSchema α] : ToJsonSchema (Option α) := ⟨@jsonSchema α _⟩

/-- Merge extra key/value pairs onto an object schema. The `tool_args` DSL uses
    this to add `description`/constraints onto a field's derived base schema. -/
def mergeObj (base : Json) (extra : List (String × Json)) : Json :=
  match base with
  | .obj m => Json.mkObj (m.toList ++ extra)
  | _      => Json.mkObj extra

end ToJsonSchema

/-- Generate a `ToJsonSchema` instance for one non-parametric structure. -/
private def mkToJsonSchema (declName : Name) : CommandElabM Bool := do
  unless isStructure (← getEnv) declName do
    return false
  let cmd ← liftTermElabM do
    let indVal ← getConstInfoInduct declName
    if indVal.numParams != 0 then
      throwError "ToJsonSchema: only non-parametric structures are supported (M1)"
    let env ← getEnv
    let mut props : Array (TSyntax `term) := #[]
    let mut reqs  : Array (TSyntax `term) := #[]
    for f in getStructureFields env declName do
      let projType ← inferType (← mkConstWithFreshMVarLevels (declName ++ f))
      let (fieldTypeStx, isOpt) ← forallTelescopeReducing projType fun _ body => do
        return (← Lean.PrettyPrinter.delab body, body.isAppOf ``Option)
      let key := quote f.getString!
      props := props.push (← `(($key, @ToJsonSchema.jsonSchema $fieldTypeStx _)))
      unless isOpt do
        reqs := reqs.push (← `(Json.str $key))
    let structId := mkIdent declName
    `(command|
      instance : ToJsonSchema $structId where
        jsonSchema := Json.mkObj
          [("type", Json.str "object"),
           ("properties", Json.mkObj [$props,*]),
           ("required", Json.arr #[$reqs,*]),
           ("additionalProperties", Json.bool false)])
  elabCommand cmd
  return true

private def toJsonSchemaHandler : DerivingHandler := fun declNames => do
  let mut allOk := true
  for declName in declNames do
    unless (← mkToJsonSchema declName) do
      allOk := false
  return allOk

initialize
  registerDerivingHandler ``ToJsonSchema toJsonSchemaHandler

end Turnstile
