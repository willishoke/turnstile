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

/-- A resource the client can read — its `read` handler can be dynamic. -/
def manual : Resource :=
  { uri := "turnstile://manual", name := "Manual",
    description := "How to use this server.", mimeType := "text/markdown",
    read := pure "# Turnstile demo\nCall `greet` with a `name`." }

/-- A named prompt. -/
def greetPrompt : Prompt :=
  { name := "greet-someone", description := "Ask the model to greet a person by name.",
    get := pure (textPrompt "Greet someone by name using the greet tool.") }

def main : IO Unit :=
  Server.run { tools := [greet], resources := [manual], prompts := [greetPrompt] }
