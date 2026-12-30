/// Release preparation tool for the Splendid BLE plugin.
///
/// Run from the project root:
///
/// ```bash
/// dart tool/prepare_release.dart
/// ```
///
/// Performs these steps and prints a summary:
/// 1. Version consistency: the `pubspec.yaml` version and the newest
///    `CHANGELOG.md` heading must agree, the changelog entry must not be
///    empty, and the release tag (`v<version>`) must not already exist on
///    the `origin` remote.
/// 2. Static analysis: runs `flutter analyze --no-fatal-infos`, the same
///    command used by CI.
/// 3. Test suite: runs `flutter test` and reports passed, failed, and skipped
///    counts, listing the names of failing tests.
/// 4. Publish dry run: runs `flutter pub publish --dry-run`. Exit code 0
///    passes, 65 (pub's "warnings") is reported as a warning, anything else
///    fails.
///
/// The process exits with code 1 if any step fails, so the release workflow
/// can use it as a gate. Colors and the spinner are disabled when stdout is not
/// a terminal or `NO_COLOR` is set.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Whether ANSI colors and animation should be used.
final bool _fancy =
    stdout.hasTerminal && !Platform.environment.containsKey('NO_COLOR');

/// Status values for a step result.
const String _pass = 'pass';
const String _warn = 'warn';
const String _fail = 'fail';

/// Outcome of one release step: a `status`, one-line `summary`, and extra
/// `details` lines shown beneath it.
typedef StepResult = ({String status, String summary, List<String> details});

/// Wraps [text] in the ANSI [code] when colors are enabled.
String _c(String code, String text) =>
    _fancy ? '\x1B[${code}m$text\x1B[0m' : text;

// Pen colors
String _green(String t) => _c('32', t);
String _red(String t) => _c('31', t);
String _yellow(String t) => _c('33', t);
String _cyan(String t) => _c('36', t);
String _dim(String t) => _c('2', t);
String _bold(String t) => _c('1', t);

/// Icon for a step [status].
String _icon(String status) => switch (status) {
      _pass => _green('✔'),
      _warn => _yellow('▲'),
      _ => _red('✘'),
    };

Future<void> main() async {
  if (!File('pubspec.yaml').existsSync()) {
    stderr.writeln('Run this tool from the flutter_splendid_ble project root.');
    exit(2);
  }

  _printHeader();

  final (String, StepResult) versions = (
    'Version consistency',
    await _step('Checking version consistency', _checkVersions),
  );
  final (String, StepResult) analysis = (
    'Static analysis',
    await _step('Running flutter analyze', _runAnalyze),
  );
  final (String, StepResult) tests = (
    'Tests',
    await _step('Running tests', _runTests),
  );
  final (String, StepResult) publish = (
    'Publish dry run',
    await _step('Running flutter pub publish --dry-run', _runPublishDryRun),
  );
  final List<(String, StepResult)> results = <(String, StepResult)>[
    versions,
    analysis,
    tests,
    publish,
  ];

  _printSummary(results);
  final bool failed =
      results.any(((String, StepResult) r) => r.$2.status == _fail);
  exit(failed ? 1 : 0);
}

/// Prints the title banner with the version being prepared.
void _printHeader() {
  const String title = 'Splendid BLE · Release Preparation';
  final String bar = '─' * (title.length + 4);
  stdout
    ..writeln()
    ..writeln(_cyan('╭$bar╮'))
    ..writeln('${_cyan('│')}  ${_bold(title)}  ${_cyan('│')}')
    ..writeln(_cyan('╰$bar╯'))
    ..writeln();
}

/// Runs [action] under a [label], showing a spinner while it works, then
/// prints the result and returns it.
///
/// The [action] may update the label shown next to the spinner through
/// [_progress].
Future<StepResult> _step(
  String label,
  Future<StepResult> Function() action,
) async {
  _progress = '';
  const List<String> frames = <String>[
    '⠋',
    '⠙',
    '⠹',
    '⠸',
    '⠼',
    '⠴',
    '⠦',
    '⠧',
    '⠇',
    '⠏',
  ];
  int frame = 0;
  Timer? timer;
  if (_fancy) {
    timer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      stdout.write(
        '\r\x1B[2K${_cyan(frames[frame++ % frames.length])} $label ${_dim(_progress)}',
      );
    });
  } else {
    stdout.writeln('$label...');
  }

  final StepResult result = await action();
  timer?.cancel();
  if (_fancy) {
    stdout.write('\r\x1B[2K');
  }
  stdout.writeln(
    '${_icon(result.status)} ${_bold(label)}  ${_dim(result.summary)}',
  );
  for (final String line in result.details) {
    stdout.writeln('    $line');
  }
  stdout.writeln();
  return result;
}

/// Short progress text shown beside the spinner for the running step.
String _progress = '';

/// Verifies the pubspec and CHANGELOG versions agree, the newest changelog
/// entry has content, and the release tag is not already taken.
Future<StepResult> _checkVersions() async {
  final List<String> details = <String>[];
  bool ok = true;

  String? read(String file, RegExp pattern) {
    final File f = File(file);
    return f.existsSync()
        ? pattern.firstMatch(f.readAsStringSync())?.group(1)
        : null;
  }

  final String? pubspec =
      read('pubspec.yaml', RegExp(r'^version:\s*(\S+)', multiLine: true));
  final String? changelog =
      read('CHANGELOG.md', RegExp(r'^##\s*\[?v?([^\]\s]+)', multiLine: true));

  details.add(
    '${_green('●')} ${'pubspec.yaml'.padRight(22)} ${pubspec ?? _red('not found')}',
  );
  if (pubspec == null) {
    ok = false;
  }

  final bool changelogMatches = changelog != null && changelog == pubspec;
  if (!changelogMatches) {
    ok = false;
  }
  details.add(
    '${changelogMatches ? _green('✔') : _red('✘')} ${'CHANGELOG.md (newest)'.padRight(22)} ${changelog ?? _red('not found')}',
  );

  // The newest changelog section must contain at least one entry.
  if (changelogMatches) {
    final List<String> lines = File('CHANGELOG.md').readAsLinesSync();
    final int start = lines
        .indexWhere((String l) => RegExp(r'^##\s*\[?v?[^\]\s]+').hasMatch(l));
    int entries = 0;
    for (int i = start + 1;
        i < lines.length && !lines[i].startsWith('## ');
        i++) {
      if (lines[i].trim().isNotEmpty) {
        entries++;
      }
    }
    if (entries == 0) {
      ok = false;
      details.add('${_red('✘')} CHANGELOG entry for $changelog is empty');
    }
  }

  // The release tag must not exist yet on the remote.
  if (pubspec != null) {
    final ProcessResult tag = await Process.run('git', <String>[
      'ls-remote',
      '--tags',
      'origin',
      'refs/tags/v$pubspec',
    ]);
    if (tag.exitCode != 0) {
      details
          .add('${_yellow('▲')} could not check for tag v$pubspec on origin');
    } else if ((tag.stdout as String).trim().isNotEmpty) {
      ok = false;
      details.add(
        '${_red('✘')} tag v$pubspec already exists; bump the version in pubspec.yaml',
      );
    } else {
      details
          .add('${_green('✔')} ${'tag v$pubspec'.padRight(22)} not yet used');
    }
  }

  return (
    status: ok ? _pass : _fail,
    summary: ok ? 'ready to release ${pubspec ?? ''}' : 'version checks failed',
    details: details,
  );
}

/// Runs `flutter analyze --no-fatal-infos`, the same command used by CI, and
/// lists the reported issues when it fails.
Future<StepResult> _runAnalyze() async {
  final ProcessResult result =
      await Process.run('flutter', <String>['analyze', '--no-fatal-infos']);
  final String output = '${result.stdout}\n${result.stderr}';
  final List<String> issues = output
      .split('\n')
      .map((String l) => l.trim())
      .where((String l) => RegExp('^(error|warning|info) •').hasMatch(l))
      .toList();
  if (result.exitCode == 0) {
    return (
      status: _pass,
      summary: issues.isEmpty
          ? 'no issues found'
          : '${issues.length} info-level issues',
      details: <String>[],
    );
  }
  return (
    status: _fail,
    summary: 'flutter analyze failed',
    details: <String>[
      for (final String issue in issues.take(15)) '${_red('✘')} $issue',
      if (issues.length > 15) _dim('… and ${issues.length - 15} more'),
      if (issues.isEmpty) ..._tail(output),
    ],
  );
}

/// Runs `flutter test` with the JSON reporter and summarizes the outcome.
Future<StepResult> _runTests() async {
  final Process process =
      await Process.start('flutter', <String>['test', '--reporter', 'json']);
  final Map<int, String> names = <int, String>{};
  final List<String> failures = <String>[];
  int passed = 0;
  int failed = 0;
  int skipped = 0;
  final StringBuffer errors = StringBuffer();

  final Future<void> out = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .forEach((String raw) {
    Map<String, dynamic> event;
    try {
      event = jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return;
    }
    if (event['type'] == 'testStart') {
      final Map<String, dynamic> test = event['test'] as Map<String, dynamic>;
      names[test['id'] as int] = test['name'] as String;
    } else if (event['type'] == 'testDone' && event['hidden'] != true) {
      final String name = names[event['testID'] as int] ?? 'unknown';
      if (event['skipped'] == true) {
        skipped++;
      } else if (event['result'] == 'success') {
        passed++;
      } else {
        failed++;
        failures.add(name);
      }
      _progress = '$passed passed${failed > 0 ? ', $failed failed' : ''}';
    }
  });
  final Future<void> err =
      process.stderr.transform(utf8.decoder).forEach(errors.write);
  final int code = await process.exitCode;
  await out;
  await err;

  final String summary = '$passed passed · $failed failed · $skipped skipped';
  if (failed == 0 && code == 0) {
    return (status: _pass, summary: summary, details: <String>[]);
  }
  final List<String> details = <String>[
    for (final String name in failures.take(15)) '${_red('✘')} $name',
    if (failures.length > 15) _dim('… and ${failures.length - 15} more'),
    if (failures.isEmpty && errors.isNotEmpty) ..._tail(errors.toString()),
  ];
  return (status: _fail, summary: summary, details: details);
}

/// Runs `flutter pub publish --dry-run` and interprets its exit code.
///
/// Exit code 0 means no problems, 65 means pub reported warnings, and any
/// other code is an error that would block publishing.
Future<StepResult> _runPublishDryRun() async {
  final ProcessResult result =
      await Process.run('flutter', <String>['pub', 'publish', '--dry-run']);
  final String output = '${result.stdout}\n${result.stderr}';
  final List<String> lines =
      output.split('\n').map((String l) => l.trimRight()).toList();

  // Pub prints the problem list after a "Package has N warning(s)" or
  // "...error(s)" line; surface the lines that carry '*' bullets.
  final List<String> problems = lines
      .where((String l) => l.trimLeft().startsWith('* '))
      .map((String l) => l.trim())
      .toList();
  final String archive = lines.firstWhere(
    (String l) => l.startsWith('Total compressed archive size'),
    orElse: () => '',
  );

  switch (result.exitCode) {
    case 0:
      return (
        status: _pass,
        summary:
            'package is ready to publish${archive.isEmpty ? '' : ' · ${archive.trim().replaceFirst('Total compressed archive size: ', '').replaceAll(RegExp(r'\.$'), '')}'}',
        details: <String>[],
      );
    case 65:
      return (
        status: _warn,
        summary: 'publishable, with warnings',
        details: <String>[
          for (final String p in problems) '${_yellow('▲')} ${p.substring(2)}',
          if (problems.isEmpty) ..._tail(output),
          _dim(
            'Uncommitted changes are a common cause; commit before publishing.',
          ),
        ],
      );
    default:
      return (
        status: _fail,
        summary:
            'flutter pub publish --dry-run failed (exit ${result.exitCode})',
        details: problems.isEmpty
            ? _tail(output)
            : <String>[
                for (final String p in problems)
                  '${_red('✘')} ${p.substring(2)}',
              ],
      );
  }
}

/// Last few non-empty lines of [text], dimmed, for showing raw tool output.
List<String> _tail(String text) {
  final List<String> lines =
      text.split('\n').where((String l) => l.trim().isNotEmpty).toList();
  return <String>[
    for (final String l in lines.skip(lines.length > 8 ? lines.length - 8 : 0))
      _dim(l),
  ];
}

/// Prints a boxed summary of all step results and the overall verdict.
void _printSummary(List<(String, StepResult)> results) {
  final bool failed =
      results.any(((String, StepResult) r) => r.$2.status == _fail);
  final bool warned =
      results.any(((String, StepResult) r) => r.$2.status == _warn);

  stdout.writeln(_dim('─' * 48));
  for (final (String name, StepResult r) in results) {
    stdout.writeln('${_icon(r.status)} $name');
  }
  stdout.writeln();
  if (failed) {
    stdout.writeln(
      _red(
        _bold('Not ready to release. Fix the failures above and re-run.'),
      ),
    );
  } else if (warned) {
    stdout
        .writeln(_yellow(_bold('Ready to release, with warnings to review.')));
  } else {
    stdout.writeln(_green(_bold('All checks passed. Ready to release! 🚀')));
  }
  stdout.writeln();
}
