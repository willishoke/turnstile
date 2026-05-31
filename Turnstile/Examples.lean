import Turnstile

/-!
# DSL examples + schema golden checks

Two real tropical tools authored with the `tool_args` DSL. The `#guard`s below
are compile-time assertions: building this module (`lake build
Turnstile.Examples`) fails if the generated schema drifts. They pin the claims
we make about the DSL — descriptions from doc-comments, `minimum` from a
`where` clause, and `Option` ⇒ not required.
-/

namespace Turnstile.Examples
open Lean Turnstile

tool_args Replicate where
  /-- Registered program type name -/
  program : String
  /-- Number of instances to create -/
  count : Nat where 1 ≤ count
  /-- Name prefix (default: lowercase program name). Instances are named prefix1, prefix2, … -/
  name_prefix : Option String
  /-- Compile-time type args applied to every created instance, e.g. {"N": 8}. Omit for non-generic programs. -/
  type_args : Option Json

tool_args StartAudio where
  /-- Optional partial device name match -/
  device_name : Option String
  /-- DAC sample rate in Hz (default 44100). Used only on first DAC creation. -/
  sample_rate : Option Nat where 1 ≤ sample_rate
  /-- DAC output channel count (default 2). Used only on first DAC creation. -/
  channels : Option Nat where 1 ≤ channels

/-- Look up `properties.<field>.<key>` in a generated object schema. -/
private def probe (schema : Json) (field key : String) : Option Json := do
  let props ← (schema.getObjVal? "properties").toOption
  let f ← (props.getObjVal? field).toOption
  (f.getObjVal? key).toOption

/-- The `required` array of a generated object schema, as compact JSON. -/
private def requiredOf (schema : Json) : Option String :=
  ((schema.getObjVal? "required").toOption).map Json.compress

-- Replicate: count is integer with minimum 1 (from `where 1 ≤ count`),
-- required is exactly [program, count], type_args is an opaque object.
#guard (probe (ToJsonSchema.jsonSchema (α := Replicate)) "count" "minimum").map Json.compress == some "1"
#guard (probe (ToJsonSchema.jsonSchema (α := Replicate)) "count" "type").map Json.compress == some "\"integer\""
#guard (probe (ToJsonSchema.jsonSchema (α := Replicate)) "type_args" "type").map Json.compress == some "\"object\""
#guard requiredOf (ToJsonSchema.jsonSchema (α := Replicate)) == some "[\"program\",\"count\"]"

-- StartAudio: sample_rate/channels are integer with minimum 1; all fields
-- optional so required is empty; descriptions come straight from doc-comments.
#guard (probe (ToJsonSchema.jsonSchema (α := StartAudio)) "sample_rate" "minimum").map Json.compress == some "1"
#guard (probe (ToJsonSchema.jsonSchema (α := StartAudio)) "sample_rate" "type").map Json.compress == some "\"integer\""
#guard (probe (ToJsonSchema.jsonSchema (α := StartAudio)) "device_name" "description").map Json.compress
        == some "\"Optional partial device name match\""
#guard requiredOf (ToJsonSchema.jsonSchema (α := StartAudio)) == some "[]"

end Turnstile.Examples
