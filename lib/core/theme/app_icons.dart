import 'package:flutter/widgets.dart';

/// Every icon of the app, by what it means here.
///
/// They come from Lucide (lucide.dev), as one font in `assets/fonts`. A release
/// build keeps only the ones below. To add one, look up its code in
/// `codepoints.json` of the same Lucide version: see docs/design-system.md.
abstract final class AppIcons {
  static const home = IconData(0xe0f5, fontFamily: _font); // house
  static const alarm = IconData(0xe03a, fontFamily: _font); // alarm-clock
  static const alarmOff =
      IconData(0xe23b, fontFamily: _font); // alarm-clock-off
  static const workspaces = IconData(0xe0ff, fontFamily: _font); // layout-grid
  static const note = IconData(0xe0cc, fontFamily: _font); // file-text
  static const settings = IconData(0xe154, fontFamily: _font); // settings
  static const add = IconData(0xe13d, fontFamily: _font); // plus
  static const search = IconData(0xe151, fontFamily: _font); // search
  static const nothingFound = IconData(0xe4ad, fontFamily: _font); // search-x
  static const more = IconData(0xe0b7, fontFamily: _font); // ellipsis-vertical
  static const close = IconData(0xe1b2, fontFamily: _font); // x
  static const check = IconData(0xe06c, fontFamily: _font); // check
  static const edit = IconData(0xe1f9, fontFamily: _font); // pencil
  static const copy = IconData(0xe09e, fontFamily: _font); // copy
  static const delete = IconData(0xe18e, fontFamily: _font); // trash-2
  static const undo = IconData(0xe2a1, fontFamily: _font); // undo-2
  static const skip = IconData(0xe160, fontFamily: _font); // skip-forward
  static const archive = IconData(0xe041, fontFamily: _font); // archive
  static const unarchive =
      IconData(0xe2cd, fontFamily: _font); // archive-restore
  static const goBack = IconData(0xe048, fontFamily: _font); // arrow-left
  static const previous = IconData(0xe06e, fontFamily: _font); // chevron-left
  static const next = IconData(0xe06f, fontFamily: _font); // chevron-right
  static const choose = IconData(0xe06d, fontFamily: _font); // chevron-down
  static const openOutside =
      IconData(0xe0b9, fontFamily: _font); // external-link
  static const task = IconData(0xe16a, fontFamily: _font); // square-check-big
  static const done = IconData(0xe07c, fontFamily: _font); // circle-check-big
  static const event = IconData(0xe2b9, fontFamily: _font); // calendar-days
  static const calendar = IconData(0xe063, fontFamily: _font); // calendar
  static const clock = IconData(0xe087, fontFamily: _font); // clock
  static const repeat = IconData(0xe146, fontFamily: _font); // repeat
  static const bell = IconData(0xe059, fontFamily: _font); // bell
  static const bellOff = IconData(0xe05a, fontFamily: _font); // bell-off
  static const important = IconData(0xe0d1, fontFamily: _font); // flag
  static const place = IconData(0xe111, fontFamily: _font); // map-pin
  static const sound = IconData(0xe122, fontFamily: _font); // music
  static const mic = IconData(0xe118, fontFamily: _font); // mic
  static const ai = IconData(0xe412, fontFamily: _font); // sparkles
  static const offline = IconData(0xe08d, fontFamily: _font); // cloud-off
  static const late = IconData(0xe077, fontFamily: _font); // circle-alert
  static const problem = IconData(0xe193, fontFamily: _font); // triangle-alert
  static const help =
      IconData(0xe082, fontFamily: _font); // circle-question-mark
  static const info = IconData(0xe0f9, fontFamily: _font); // info
  static const privacy = IconData(0xe158, fontFamily: _font); // shield
  static const show = IconData(0xe0ba, fontFamily: _font); // eye
  static const hide = IconData(0xe0bb, fontFamily: _font); // eye-off
  static const blocked = IconData(0xe051, fontFamily: _font); // ban
  static const sun = IconData(0xe178, fontFamily: _font); // sun
  static const file = IconData(0xe0c0, fontFamily: _font); // file
  static const image = IconData(0xe0f6, fontFamily: _font); // image
  static const video = IconData(0xe0d0, fontFamily: _font); // film
  static const folder = IconData(0xe0d7, fontFamily: _font); // folder
  static const school = IconData(0xe234, fontFamily: _font); // graduation-cap
  static const work = IconData(0xe062, fontFamily: _font); // briefcase
  static const health = IconData(0xe0f2, fontFamily: _font); // heart
  static const money = IconData(0xe204, fontFamily: _font); // wallet
  static const travel = IconData(0xe1de, fontFamily: _font); // plane
  static const person = IconData(0xe19f, fontFamily: _font); // user
  static const people = IconData(0xe1a4, fontFamily: _font); // users
  static const idea = IconData(0xe1c2, fontFamily: _font); // lightbulb
  static const code = IconData(0xe206, fontFamily: _font); // code-xml
  static const shopping = IconData(0xe15b, fontFamily: _font); // shopping-bag

  static const _font = 'Lucide';
}
