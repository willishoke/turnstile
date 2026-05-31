import Turnstile

/-!
# DSL examples — two real tropical tools

Authored with the `tool_args` DSL: doc-comments become JSON-Schema
`description`s, and a `where n ≤ field` clause becomes a `minimum`. The
generated `inputSchema` reproduces tropical's hand-written schema (and, for
`count`, improves on it with a `minimum` tropical lacked).

Build this module to print the generated schemas:
  `lake build Turnstile.Examples`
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

#eval (ToJsonSchema.jsonSchema (α := Replicate)).compress
#eval (ToJsonSchema.jsonSchema (α := StartAudio)).compress

end Turnstile.Examples
