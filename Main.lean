import Turnstile

open Lean Turnstile

/-- A demo tool. The `inputSchema` is hand-written in M1; deriving it from a
    Lean argument type is the next layer (see ARCHITECTURE.md). -/
def greet : Tool where
  name        := "greet"
  description := "Say hello to someone."
  inputSchema := Json.mkObj [
    ("type", Json.str "object"),
    ("properties", Json.mkObj [
      ("name", Json.mkObj [("type", Json.str "string")])]),
    ("required", Json.arr #[Json.str "name"]),
    ("additionalProperties", Json.bool false)]
  handler := fun args => do
    let who := (args.getObjValAs? String "name").toOption.getD "world"
    return textResult s!"Hello, {who}!"

def main : IO Unit :=
  Server.run { tools := [greet] }
