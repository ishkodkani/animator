//// The library of saved drawings. A drawing is a name and the source of its draw
//// function.

import gleam/dynamic/decode
import gleam/json
import gleam/list

// ── localStorage (data_ffi.mjs) ───────────────────────────────────────────────

/// The string stored in localStorage under key, or an Error if there isn't one.
@external(javascript, "./data_ffi.mjs", "storageGet")
pub fn storage_get(key: String) -> Result(String, Nil)

/// Store value in localStorage under key, replacing anything already there. If that
/// isn't possible, this logs the reason to the browser console.
@external(javascript, "./data_ffi.mjs", "storageSet")
pub fn storage_set(key: String, value: String) -> Nil

// ── The new-drawing prompt (data_ffi.mjs) ─────────────────────────────────────

/// Prompt the user to name a new drawing; "" (empty string) means they
/// cancelled or left it blank.
@external(javascript, "./data_ffi.mjs", "promptDrawingName")
pub fn prompt_drawing_name() -> String

// One localStorage entry holds both the drawings and the name that was open.
// Keeping this format here keeps app.gleam focused on the user interface.
const library_key = "animator-drawing-library"

pub fn load_library(
  defaults: List(#(String, String)),
) -> #(List(#(String, String)), String) {
  case storage_get(library_key) {
    Error(Nil) -> #(defaults, first_name(defaults))
    Ok(saved) ->
      case json.parse(saved, library_decoder()) {
        Ok(#(drawings, active)) -> {
          let active = case
            list.any(drawings, fn(drawing) { drawing.0 == active })
          {
            True -> active
            False -> first_name(drawings)
          }
          #(drawings, active)
        }
        Error(_) -> #(defaults, first_name(defaults))
      }
  }
}

pub fn save_library(drawings: List(#(String, String)), active: String) -> Nil {
  let value =
    json.object([
      #("active", json.string(active)),
      #(
        "drawings",
        json.array(drawings, fn(drawing) {
          json.object([
            #("name", json.string(drawing.0)),
            #("source", json.string(drawing.1)),
          ])
        }),
      ),
    ])
  storage_set(library_key, json.to_string(value))
}

fn library_decoder() -> decode.Decoder(#(List(#(String, String)), String)) {
  use active <- decode.field("active", decode.string)
  use drawings <- decode.field(
    "drawings",
    decode.list({
      use name <- decode.field("name", decode.string)
      use source <- decode.field("source", decode.string)
      decode.success(#(name, source))
    }),
  )
  decode.success(#(drawings, active))
}

fn first_name(drawings: List(#(String, String))) -> String {
  case drawings {
    [first, ..] -> first.0
    [] -> ""
  }
}
