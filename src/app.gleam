//// Animator -- an application for program-generated drawings.

import builtins
import data
import drawing
import editor
import errors
import examples
import gleam/float
import gleam/int
import gleam/list
import gleam/result
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import parser
import render
import shape.{type Path}

pub const public_url = "https://ishkodkani.github.io/animator/"

pub const include_app_in_gallery = False

pub const video_url = ""

pub const include_video_in_gallery = False

const default_code =
  "fn draw(shape_slider: Int) -> List(Path) {\n  [Path(Line(Point(0, 0), Point(100, 100)), 0, 10, 2)]\n}\n"

const chaos_colors = [
  "#ff4fd8",
  "#7cff00",
  "#00e5ff",
  "#ff7a00",
  "#b15cff",
  "#fff44f",
  "#ff3b30",
]

pub type Model {
  Model(
    source: String,
    code_open: Bool,
    output: String,
    drawings: List(#(String, String)),
    selected: String,
    shape_slider: Int,
    speed: Float,
    color: String,
    style_index: Int,
    thickness_scale: Float,
  )
}

pub type Msg {
  SetCode(String)
  ToggleCode
  SetShapeSlider(Int)
  SetSpeed(String)
  SetColor(String)
  SetThickness(String)
  ScrambleStyle
  SelectDrawing(String)
  NewDrawing
}

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let #(drawings, selected) = data.load_library(examples.all)
  let source = source_for(selected, drawings) |> result.unwrap(or: default_code)
  #(
    Model(
      source: source,
      code_open: True,
      output: "",
      drawings: drawings,
      selected: selected,
      shape_slider: 10,
      speed: 1.0,
      color: "#8be9fd",
      style_index: 0,
      thickness_scale: 1.0,
    ),
    effect.batch([
      editor.mount(source, SetCode),
      effect.from(fn(dispatch) { dispatch(SetCode(source)) }),
    ]),
  )
}

fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      |> result.map_error(errors.error_message)
  }
}

fn source_for(
  selected: String,
  drawings: List(#(String, String)),
) -> Result(String, Nil) {
  list.find_map(drawings, fn(drawing) {
    case drawing.0 == selected {
      True -> Ok(drawing.1)
      False -> Error(Nil)
    }
  })
}

fn replace_source(
  drawings: List(#(String, String)),
  selected: String,
  source: String,
) -> List(#(String, String)) {
  list.map(drawings, fn(drawing) {
    case drawing.0 == selected {
      True -> #(drawing.0, source)
      False -> drawing
    }
  })
}

fn replace_or_add(
  drawings: List(#(String, String)),
  name: String,
  source: String,
) -> List(#(String, String)) {
  case list.any(drawings, fn(drawing) { drawing.0 == name }) {
    True -> replace_source(drawings, name, source)
    False -> list.append(drawings, [#(name, source)])
  }
}

fn show_result(
  shape_slider: Int,
  source: String,
  color: String,
  thickness_scale: Float,
) -> String {
  case run_source(shape_slider, source) {
    Ok(paths) -> {
      render.reset_clock()
      render.set_drawing(
        list.map(paths, fn(path) {
          render.style_path(path, color, thickness_scale)
        }),
      )
      ""
    }
    Error(message) -> {
      render.set_drawing([])
      message
    }
  }
}

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    SetShapeSlider(value) -> {
      let value = int.clamp(value, min: 0, max: 100)
      #(
        Model(
          ..model,
          shape_slider: value,
          output: show_result(
            value,
            model.source,
            model.color,
            model.thickness_scale,
          ),
        ),
        effect.none(),
      )
    }

    SetSpeed(text) ->
      case parse_speed(text) {
        Ok(value) -> {
          render.set_speed(value)
          #(Model(..model, speed: value), effect.none())
        }
        Error(Nil) -> #(model, effect.none())
      }

    SetColor(color) -> #(
      Model(
        ..model,
        color: color,
        output: show_result(
          model.shape_slider,
          model.source,
          color,
          model.thickness_scale,
        ),
      ),
      effect.none(),
    )

    SetThickness(text) ->
      case float.parse(text) {
        Ok(scale) -> #(
          Model(
            ..model,
            thickness_scale: scale,
            output: show_result(
              model.shape_slider,
              model.source,
              model.color,
              scale,
            ),
          ),
          effect.none(),
        )
        Error(Nil) -> #(model, effect.none())
      }

    ScrambleStyle -> {
      let index =
        int.remainder(model.style_index + 1, list.length(chaos_colors))
        |> result.unwrap(or: 0)
      let color = chaos_color(index, chaos_colors)
      #(
        Model(
          ..model,
          color: color,
          style_index: index,
          output: show_result(
            model.shape_slider,
            model.source,
            color,
            model.thickness_scale,
          ),
        ),
        effect.none(),
      )
    }

    SelectDrawing("__new__") -> update(model, NewDrawing)

    SelectDrawing(name) ->
      case source_for(name, model.drawings) {
        Error(Nil) -> #(model, effect.none())
        Ok(source) -> {
          let next =
            Model(
              ..model,
              source: source,
              selected: name,
              output: show_result(
                model.shape_slider,
                source,
                model.color,
                model.thickness_scale,
              ),
            )
          data.save_library(model.drawings, name)
          #(next, editor.mount(source, SetCode))
        }
      }

    NewDrawing -> {
      let name = data.prompt_drawing_name()
      case name == "" {
        True -> #(model, effect.none())
        False -> {
          let drawings = replace_or_add(model.drawings, name, default_code)
          let next =
            Model(
              ..model,
              source: default_code,
              selected: name,
              drawings: drawings,
              output: show_result(
                model.shape_slider,
                default_code,
                model.color,
                model.thickness_scale,
              ),
            )
          data.save_library(drawings, name)
          #(next, editor.mount(default_code, SetCode))
        }
      }
    }

    SetCode(text) -> {
      let drawings = replace_source(model.drawings, model.selected, text)
      data.save_library(drawings, model.selected)
      #(
        Model(
          ..model,
          source: text,
          drawings: drawings,
          output: show_result(
            model.shape_slider,
            text,
            model.color,
            model.thickness_scale,
          ),
        ),
        effect.none(),
      )
    }
  }
}

fn parse_speed(text: String) -> Result(Float, Nil) {
  case float.parse(text) {
    Ok(value) -> Ok(value)
    Error(Nil) ->
      case int.parse(text) {
        Ok(value) -> Ok(int.to_float(value))
        Error(Nil) -> Error(Nil)
      }
  }
}

fn chaos_color(index: Int, colors: List(String)) -> String {
  case colors {
    [first, ..rest] ->
      case index {
        0 -> first
        _ -> chaos_color(index - 1, rest)
      }
    [] -> "#8be9fd"
  }
}

fn chaos_class(index: Int) -> String {
  "canvas-area chaos-" <> int.to_string(index)
}

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [editor.view_panel(ToggleCode)]),
    view_anim(model),
  ])
}

fn view_anim(model: Model) -> Element(Msg) {
  html.div([attr.class(chaos_class(model.style_index))], [
    view_reveal_code(model),
    view_controls(model),
    html.canvas([attr.id("animation-canvas"), attr.class("canvas")]),
    html.pre([attr.class("output")], [html.text(model.output)]),
  ])
}

fn view_controls(model: Model) -> Element(Msg) {
  html.div([attr.class("controls")], [
    html.label([], [
      html.text("Drawing "),
      html.select(
        [
          attr.attribute("data-test-id", "drawing-select"),
          event.on_change(SelectDrawing),
        ],
        list.append(
          list.map(model.drawings, fn(drawing) {
            html.option(
              [
                attr.value(drawing.0),
                attr.selected(drawing.0 == model.selected),
              ],
              drawing.0,
            )
          }),
          [html.option([attr.value("__new__")], "＋ New drawing")],
        ),
      ),
    ]),
    html.label([], [
      html.text("Shape "),
      html.input([
        attr.type_("range"),
        attr.min("0"),
        attr.max("100"),
        attr.value(int.to_string(model.shape_slider)),
        attr.attribute("data-test-id", "shape-slider"),
        event.on_input(fn(value) {
          case int.parse(value) {
            Ok(value) -> SetShapeSlider(value)
            Error(Nil) -> SetShapeSlider(model.shape_slider)
          }
        }),
      ]),
    ]),
    html.label([], [
      html.text("Speed "),
      html.input([
        attr.type_("range"),
        attr.min("-2"),
        attr.max("2"),
        attr.step("0.1"),
        attr.value(float.to_string(model.speed)),
        attr.attribute("data-test-id", "speed-slider"),
        event.on_input(SetSpeed),
        event.on_change(SetSpeed),
      ]),
    ]),
    html.label([], [
      html.text("Color "),
      html.input([
        attr.type_("color"),
        attr.value(model.color),
        attr.attribute("title", "Choose the line color"),
        event.on_input(SetColor),
      ]),
    ]),
    html.label([], [
      html.text("Ink "),
      html.input([
        attr.type_("range"),
        attr.min("0.5"),
        attr.max("4"),
        attr.step("0.1"),
        attr.value(float.to_string(model.thickness_scale)),
        attr.attribute("title", "Change line thickness"),
        event.on_input(SetThickness),
      ]),
    ]),
    html.button(
      [
        attr.class("chaos-button"),
        attr.attribute("title", "Cycle through an unpredictable color palette"),
        event.on_click(ScrambleStyle),
      ],
      [html.text("✦ scramble")],
    ),
  ])
}

fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> html.div([], [])
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
