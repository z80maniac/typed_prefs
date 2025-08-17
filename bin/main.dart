// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import 'lib.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var prefs = await Prefs().init();
  prefs.defaults.token;
  prefs.token = '1';

  var json = {
    'token': '123',
    'list': ['x']
  };
  if(json.containsKey('list'))
    prefs.list = json['list'] as List<String>;
}
