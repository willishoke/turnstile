import Turnstile

open Lean Turnstile

/-- A tool's arguments are an ordinary Lean type. `FromJson` decodes the call;
    `ToJsonSchema` derives the advertised `inputSchema` — no hand-written JSON. -/
structure GreetArgs where
  name : String
  deriving FromJson, ToJsonSchema

def greet : Tool :=
  Tool.typed "greet" "Say hello to someone."
    (fun (a : GreetArgs) => pure (textResult s!"Hello, {a.name}!"))

def main : IO Unit :=
  Server.run { tools := [greet] }
