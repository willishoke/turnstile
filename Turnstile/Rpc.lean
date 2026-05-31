import Lean.Data.Json

/-!
# JSON-RPC 2.0 — the wire layer

Turnstile speaks newline-delimited JSON-RPC 2.0. This module is protocol-
agnostic: it knows about requests, notifications, results, and errors, but
nothing about MCP. The MCP method set lives in `Turnstile.Mcp`.

We keep the request `id` as raw `Json` because JSON-RPC permits string,
number, or null ids, and a missing id denotes a notification.
-/

namespace Turnstile.Rpc
open Lean

/-- A decoded JSON-RPC request. `id = none` denotes a notification. -/
structure Request where
  method : String
  params : Json := Json.null
  id     : Option Json := none
  deriving Inhabited

/-- Parse one line of input into a `Request`. -/
def parseRequest (line : String) : Except String Request := do
  let j ← Json.parse line
  let method ← j.getObjValAs? String "method"
  let params := (j.getObjVal? "params").toOption.getD Json.null
  let id := (j.getObjVal? "id").toOption
  return { method, params, id }

/-- A successful JSON-RPC response. -/
def mkResult (id : Json) (result : Json) : Json :=
  Json.mkObj [("jsonrpc", Json.str "2.0"), ("id", id), ("result", result)]

/-- A JSON-RPC error response. -/
def mkError (id : Json) (code : Int) (message : String) : Json :=
  Json.mkObj [("jsonrpc", Json.str "2.0"), ("id", id),
    ("error", Json.mkObj [("code", toJson code), ("message", Json.str message)])]

/-- Standard JSON-RPC error codes used by the dispatcher. -/
def parseErrorCode : Int := -32700
def methodNotFoundCode : Int := -32601
def invalidParamsCode : Int := -32602

end Turnstile.Rpc
