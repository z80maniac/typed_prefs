// SPDX-License-Identifier: GPL-3.0-only

import 'package:typed_prefs/typed_prefs.dart';

part 'lib.g.dart';

enum YesNoMaybe {
  yes('yep'),
  no('nope'),
  maybe('dunno');

  final String s;
  static const String qq = '';
  const YesNoMaybe(this.s);
}

@TypedPrefs((
  token: 'none',
  age: 12,
  score: 6.0,
  enabled: true,
  toggle: YesNoMaybe.no,
  list: <String>[],
  listFilled: ['asd', 'qwe']
))
class Prefs {}
