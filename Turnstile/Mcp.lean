import Turnstile.Rpc
import Turnstile.Schema

/-!
# MCP protocol face

A minimal Model Context Protocol server over stdio: `initialize`,
`tools/list`, `tools/call`, and `ping`. A `Tool` is the M1 shape of the
handler abstraction — name, description, an input JSON-Schema, and a handler
from the decoded `arguments` object to MCP `content`.

In M1 the `inputSchema` is supplied by the caller. Deriving it from the
handler's argument type (and, later, validating against a refinement) is the
next layer; see ARCHITECTURE.md.
-/

namespace Turnstile
open Lean Turnstile.Rpc

/-- Protocol version advertised when the client does not pin one. -/
def defaultProtocolVersion : String := "2025-06-18"

/-- A registered MCP tool. -/
structure Tool where
  name        : String
  description : String
  /-- A JSON-Schema object describing the tool's arguments. -/
  inputSchema : Json
  /-- Handler: receives the `arguments` object, returns an MCP result object. -/
  handler     : Json → IO Json

/-- A registered MCP resource — a document or catalog the client can read. -/
structure Resource where
  uri         : String
  name        : String
  description : String := ""
  mimeType    : String := "text/plain"
  /-- Read handler: produce the resource's text contents. -/
  read        : IO String

/-- A registered MCP prompt — a named message template. -/
structure Prompt where
  name        : String
  description : String := ""
  /-- Get handler: produce the prompt result (`{messages: [...]}`). -/
  get         : IO Json

/-- A server is its identity plus tool / resource / prompt registries. -/
structure Server where
  name      : String := "turnstile"
  version   : String := "0.1.0"
  tools     : List Tool := []
  resources : List Resource := []
  prompts   : List Prompt := []

/-- Wrap a string as a single-item MCP text `content` result. -/
def textResult (s : String) : Json :=
  Json.mkObj [("content", Json.arr #[
    Json.mkObj [("type", Json.str "text"), ("text", Json.str s)]])]

/-- An MCP text result flagged as an error (`isError: true`). -/
def errorResult (s : String) : Json :=
  Json.mkObj [("content", Json.arr #[
    Json.mkObj [("type", Json.str "text"), ("text", Json.str s)]]),
    ("isError", Json.bool true)]

/-- A `prompts/get` result with a single user text message. -/
def textPrompt (text : String) : Json :=
  Json.mkObj [("messages", Json.arr #[
    Json.mkObj [("role", Json.str "user"),
                ("content", Json.mkObj [("type", Json.str "text"), ("text", Json.str text)])]])]

/-- Build a tool from a *typed* handler. The `inputSchema` is derived from `α`
    and the call's `arguments` are decoded with `FromJson`; a decode failure is
    surfaced as an MCP error result. This is the structural boundary — the
    refinement-typed `Validate` layer is designed to wrap `run` later. -/
def Tool.typed {α : Type} [FromJson α] [ToJsonSchema α]
    (name description : String) (run : α → IO Json) : Tool :=
  { name := name
    description := description
    inputSchema := @ToJsonSchema.jsonSchema α _
    handler := fun args =>
      match (fromJson? args : Except String α) with
      | .ok a    => run a
      | .error e => pure (errorResult s!"invalid arguments: {e}") }

def Server.toolByName (srv : Server) (n : String) : Option Tool :=
  srv.tools.find? (·.name == n)

def Server.resourceByUri (srv : Server) (u : String) : Option Resource :=
  srv.resources.find? (·.uri == u)

def Server.promptByName (srv : Server) (n : String) : Option Prompt :=
  srv.prompts.find? (·.name == n)

/-- The `initialize` result, echoing the client's protocol version if given. -/
def Server.initializeResult (srv : Server) (clientProtocol : Option String) : Json :=
  let caps : List (String × Json) := [("tools", Json.mkObj [])]
    ++ (if srv.resources.isEmpty then [] else [("resources", Json.mkObj [])])
    ++ (if srv.prompts.isEmpty then [] else [("prompts", Json.mkObj [])])
  Json.mkObj [
    ("protocolVersion", Json.str (clientProtocol.getD defaultProtocolVersion)),
    ("capabilities", Json.mkObj caps),
    ("serverInfo", Json.mkObj [
      ("name", Json.str srv.name), ("version", Json.str srv.version)])]

/-- The `tools/list` result. -/
def Server.toolsListResult (srv : Server) : Json :=
  let entry := fun (t : Tool) =>
    Json.mkObj [("name", Json.str t.name),
                ("description", Json.str t.description),
                ("inputSchema", t.inputSchema)]
  Json.mkObj [("tools", Json.arr (srv.tools.map entry).toArray)]

/-- The `resources/list` result. -/
def Server.resourcesListResult (srv : Server) : Json :=
  let entry := fun (r : Resource) =>
    Json.mkObj [("uri", Json.str r.uri), ("name", Json.str r.name),
                ("description", Json.str r.description), ("mimeType", Json.str r.mimeType)]
  Json.mkObj [("resources", Json.arr (srv.resources.map entry).toArray)]

/-- The `prompts/list` result. -/
def Server.promptsListResult (srv : Server) : Json :=
  let entry := fun (p : Prompt) =>
    Json.mkObj [("name", Json.str p.name), ("description", Json.str p.description)]
  Json.mkObj [("prompts", Json.arr (srv.prompts.map entry).toArray)]

/-- Dispatch one request. Returns `none` for handled notifications. -/
def Server.handle (srv : Server) (req : Request) : IO (Option Json) := do
  match req.id with
  | none =>
    -- Notifications (e.g. `notifications/initialized`) need no response.
    return none
  | some id =>
    match req.method with
    | "initialize" =>
      let clientProtocol := (req.params.getObjValAs? String "protocolVersion").toOption
      return some (mkResult id (srv.initializeResult clientProtocol))
    | "tools/list" =>
      return some (mkResult id srv.toolsListResult)
    | "tools/call" =>
      match req.params.getObjValAs? String "name" with
      | .error e => return some (mkError id invalidParamsCode s!"invalid params: {e}")
      | .ok name =>
        match srv.toolByName name with
        | none => return some (mkError id invalidParamsCode s!"unknown tool: {name}")
        | some tool =>
          let args := (req.params.getObjVal? "arguments").toOption.getD (Json.mkObj [])
          let content ← tool.handler args
          return some (mkResult id content)
    | "resources/list" =>
      return some (mkResult id srv.resourcesListResult)
    | "resources/read" =>
      match req.params.getObjValAs? String "uri" with
      | .error e => return some (mkError id invalidParamsCode s!"invalid params: {e}")
      | .ok uri =>
        match srv.resourceByUri uri with
        | none => return some (mkError id invalidParamsCode s!"unknown resource: {uri}")
        | some res =>
          let text ← res.read
          return some (mkResult id (Json.mkObj [("contents", Json.arr #[
            Json.mkObj [("uri", Json.str res.uri), ("mimeType", Json.str res.mimeType),
                        ("text", Json.str text)]])]))
    | "prompts/list" =>
      return some (mkResult id srv.promptsListResult)
    | "prompts/get" =>
      match req.params.getObjValAs? String "name" with
      | .error e => return some (mkError id invalidParamsCode s!"invalid params: {e}")
      | .ok name =>
        match srv.promptByName name with
        | none => return some (mkError id invalidParamsCode s!"unknown prompt: {name}")
        | some prompt =>
          return some (mkResult id (← prompt.get))
    | "ping" =>
      return some (mkResult id (Json.mkObj []))
    | other =>
      return some (mkError id methodNotFoundCode s!"method not found: {other}")

private partial def loop (srv : Server) (stdin stdout : IO.FS.Stream) : IO Unit := do
  let line ← stdin.getLine
  if line.isEmpty then
    return ()  -- EOF
  if line.toList.all (fun c => c.isWhitespace) then
    loop srv stdin stdout  -- skip blank lines
  else
    let respond := fun (j : Json) => do stdout.putStr (j.compress ++ "\n"); stdout.flush
    match parseRequest line with
    | .error e =>
      respond (mkError Json.null parseErrorCode s!"parse error: {e}")
    | .ok req =>
      match ← srv.handle req with
      | none => pure ()
      | some resp => respond resp
    loop srv stdin stdout

/-- Run the server: read newline-delimited JSON-RPC from stdin until EOF. -/
def Server.run (srv : Server) : IO Unit := do
  loop srv (← IO.getStdin) (← IO.getStdout)

end Turnstile
