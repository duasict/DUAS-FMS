import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Modules only stay independent as long as none of them imports another.
void main() {
  final import = RegExp(r"^(?:import|export) '([^':]+)'", multiLine: true);

  Iterable<(String, String)> importsIn(String folder) sync* {
    for (final file in Directory(folder)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      for (final match in import.allMatches(file.readAsStringSync())) {
        yield (
          file.path,
          p.posix.normalize(
              p.posix.join(p.posix.dirname(file.path), match.group(1)!)),
        );
      }
    }
  }

  test('no module imports another module', () {
    const modules = ['planning', 'flight', 'maintenance'];
    final wrong = [
      for (final module in modules)
        for (final (file, target) in importsIn('lib/modules/$module'))
          if (target.startsWith('lib/modules/') &&
              !target.startsWith('lib/modules/$module/'))
            '$file imports $target',
    ];
    expect(wrong, isEmpty);
  });

  test('the core does not depend on any module', () {
    final wrong = [
      for (final (file, target) in importsIn('lib/core'))
        if (target.startsWith('lib/modules/') ||
            target.startsWith('lib/integration/'))
          '$file imports $target',
    ];
    expect(wrong, isEmpty);
  });
}
