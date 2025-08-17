// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';

import 'package:analyzer/dart/element/element2.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import './annotations.dart';

class TypedPrefsGenerator extends GeneratorForAnnotation<TypedPrefs> {
  static const reservedFieldName = [
    'defaults',
    'fields',
    'notifiers',
    'init',
    'applyJson',
  ];

  @override
  generateForAnnotatedElement(element, annotation, buildStep) {
    if(element is! ClassElement2)
      throw Exception('@TypedPrefs can only be applied to classes');

    var className = element.name3;
    var mainLines = <String>[];
    var defaultsLines = <String>[];
    var notifierLines = <String>[];
    var mainClass = '\$${className}TypedPrefs';
    var defaultsClass = '${mainClass}Defaults';
    var defaultsVar = '_var$defaultsClass';
    var spVar = '_${mainClass}SP';
    var spPrefix = 'TypedPrefs.$className.';
    var notifiersClass = '${mainClass}Notifiers';
    var notifiersVar = '_var$notifiersClass';
    mainLines.add('late SharedPreferencesWithCache $spVar;');
    mainLines.add('extension $mainClass on $className {');
    defaultsLines.add('class $defaultsClass {');
    defaultsLines.add('const $defaultsClass();');
    notifierLines.add('class $notifiersClass {');

    var rec = annotation.read('record');
    var obj = rec.objectValue;
    var objType = obj.type;
    if(objType == null)
      throw Exception('@TypedPrefs can only accept a record');
    if(objType is! RecordType)
      throw Exception('@TypedPrefs can only accept a record');
    if(objType.positionalFields.isNotEmpty)
      throw Exception('@TypedPrefs can only accept a record with named arguments');

    var fieldNames = <String>[];
    var fromJsonLines = <String, String>{};
    for(var field in objType.namedFields) {
      var fieldName = field.name;
      if(reservedFieldName.contains(fieldName))
        throw Exception('@TypedPrefs: $fieldName: reserved name');
      var val = obj.getField(fieldName);
      if(val == null)
        throw Exception('@TypedPrefs: $fieldName: cannot determine the type');
      var valType = val.type;
      if(valType == null)
        throw Exception('@TypedPrefs: $fieldName: cannot determine the type');
      if(val.isNull)
        throw Exception('@TypedPrefs: $fieldName cannot be null');
      fieldNames.add(fieldName);

      bool addLiteral(dynamic defaultVal, String typeName, String spType, bool defaultIsConst) {
        if(defaultVal == null)
          return false;
        mainLines.add("$typeName get $fieldName => $spVar.get$spType('$spPrefix$fieldName') ?? defaults.$fieldName;");
        mainLines.add('set $fieldName($typeName \$val) {');
        mainLines.add("  $spVar.set$spType('$spPrefix$fieldName', \$val);");
        mainLines.add('  notifiers.$fieldName.value = \$val;');
        mainLines.add('}');
        defaultsLines.add('final $typeName $fieldName = ${defaultIsConst ? 'const ' : ''}${jsonEncode(defaultVal)};');
        notifierLines.add('final $fieldName = ValueNotifier<$typeName>($defaultsVar.$fieldName);');
        fromJsonLines[fieldName] = 'json[${jsonEncode(fieldName)}] as $typeName';
        return true;
      }

      var wasAdded =
        addLiteral(val.toStringValue(), 'String', 'String', false)
        || addLiteral(val.toIntValue(), 'int', 'Int', false)
        || addLiteral(val.toDoubleValue(), 'double', 'Double', false)
        || addLiteral(val.toBoolValue(), 'bool', 'Bool', false);
      if(wasAdded)
        continue;

      var type = val.type;
      if(type == null) {
        throw Exception('$fieldName has unsupported type');
      }
      var el = type.element3;
      if(el == null) {
        throw Exception('$fieldName has unsupported type');
      }
      var typeName = el.name3;

      if(type.isDartCoreList && el is ClassElement2 && type is InterfaceType) {
        var listType = type.typeArguments.first;
        var listTypeName = listType.element3?.name3;
        if(listTypeName == null || !listType.isDartCoreString)
          throw Exception('$fieldName has unsupported list type: $listTypeName (only List<String> is supported)');
        var defaultVal = val.toListValue()!.map((v) => v.toStringValue()!).toList();
        addLiteral(defaultVal, '$typeName<$listTypeName>', 'StringList', true);
        continue;
      }

      if(el is EnumElement2) {
        var valName = val.variable2?.name3;
        if(valName == null)
          throw Exception('$fieldName has undefined value name');
        var defaultVal = '$typeName.$valName';
        mainLines.add('$typeName get $fieldName {');
        mainLines.add("var strVal = $spVar.getString('$spPrefix$fieldName') ?? defaults.$fieldName.name;");
        mainLines.add('try {');
        mainLines.add('  return $typeName.values.byName(strVal);');
        mainLines.add('} catch(e) {');
        mainLines.add('  return defaults.$fieldName;');
        mainLines.add('}');
        mainLines.add('}');
        mainLines.add('set $fieldName($typeName \$val) {');
        mainLines.add("  $spVar.setString('$spPrefix$fieldName', \$val.name);");
        mainLines.add('  notifiers.$fieldName.value = \$val;');
        mainLines.add('}');
        defaultsLines.add('final $typeName $fieldName = $defaultVal;');
        notifierLines.add('final $fieldName = ValueNotifier<$typeName>($defaultsVar.$fieldName);');
        fromJsonLines[fieldName] = '$typeName.values.byName(json[${jsonEncode(fieldName)}])';
        continue;
      }

      throw Exception('$fieldName has unsupported type: $typeName');
    }

    mainLines.add('');
    mainLines.add('$defaultsClass get defaults => $defaultsVar;');
    mainLines.add('$notifiersClass get notifiers => $notifiersVar;');
    mainLines.add('List<String> get fields => ${jsonEncode(fieldNames)};');
    mainLines.add('');
    mainLines.add('Future<$className> init() async {');
    mainLines.add('  $spVar = await SharedPreferencesWithCache.create(');
    mainLines.add('    cacheOptions: const SharedPreferencesWithCacheOptions(');
    mainLines.add('      allowList: {${fieldNames.map((name) => jsonEncode('$spPrefix$name')).join(', ')}}');
    mainLines.add('    )');
    mainLines.add('  );');
    mainLines.add('  return this;');
    mainLines.add('}');
    mainLines.add('');
    mainLines.add('void applyJson(Map<String, dynamic> json) {');
    for(var fieldName in fieldNames) {
      mainLines.add('  if(json.containsKey(${jsonEncode(fieldName)}))');
      mainLines.add('    $fieldName = ${fromJsonLines[fieldName]};');
    }
    mainLines.add('}');
    mainLines.add('');

    mainLines.add('}');
    defaultsLines.add('}');
    notifierLines.add('}');

    var lines = [
      '// ignore_for_file: prefer_single_quotes',
      ...defaultsLines,
      'const $defaultsVar = $defaultsClass();',
      ...notifierLines,
      'final $notifiersVar = $notifiersClass();',
      ...mainLines
    ];
    var code = lines.join('\n');
    return code;
  }
}

Builder typedPrefsBuilderFactory(BuilderOptions options) =>
    SharedPartBuilder([TypedPrefsGenerator()], 'typed_prefs');
