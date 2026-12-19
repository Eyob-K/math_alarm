import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:alarm/alarm.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final alarmsChanged = ValueNotifier<int>(0);
bool ringScreenOpen = false;

// ───────────────────────── Levels ─────────────────────────

enum Level { easy, medium, hard }

extension LevelX on Level {
  String get label => name[0].toUpperCase() + name.substring(1);
  int get seconds => switch (this) {
        Level.easy => 30,
        Level.medium => 45,
        Level.hard => 60,
      };
  Color get color => switch (this) {
        Level.easy => Colors.green,
        Level.medium => Colors.orange,
        Level.hard => Colors.red,
      };
  String get description => switch (this) {
        Level.easy => '1 operator (e.g. 47 + 36)',
        Level.medium => '2 operators (e.g. 12 × 5 − 18)',
        Level.hard => '3 operators with exponent (e.g. 4² + 7 × 3 − 9)',
      };
}

// ───────────────────────── Challenge ─────────────────────────

class Challenge {
  final String text;
  final int answer;
  Challenge(this.text, this.answer);

  static const _sup = {2: '²', 3: '³'};

  static Challenge generate(Level level, Random r) {
    final opCount = switch (level) {
      Level.easy => 1,
      Level.medium => 2,
      Level.hard => 3,
    };
    const basic = ['+', '-', '×'];
    final ops = List<String>.generate(opCount, (_) => basic[r.nextInt(3)]);
    if (level == Level.hard) ops[r.nextInt(opCount)] = '^';

    final nums = List<int>.filled(opCount + 1, 0);
    for (var i = 0; i < nums.length; i++) {
      final timesNearby =
          (i > 0 && ops[i - 1] == '×') || (i < ops.length && ops[i] == '×');
      if (timesNearby) {
        nums[i] = 2 + r.nextInt(11); // 2..12
      } else {
        final lo = level == Level.hard ? 5 : 10;
        final hi = level == Level.easy ? 99 : (level == Level.medium ? 60 : 40);
        nums[i] = lo + r.nextInt(hi - lo + 1);
      }
    }
    for (var k = 0; k < ops.length; k++) {
      if (ops[k] == '^') {
        nums[k] = 2 + r.nextInt(8); // base 2..9
        nums[k + 1] = 2 + r.nextInt(2); // exponent 2..3
      }
    }

    final sb = StringBuffer('${nums[0]}');
    for (var k = 0; k < ops.length; k++) {
      if (ops[k] == '^') {
        sb.write(_sup[nums[k + 1]]);
      } else {
        sb.write(' ${ops[k]} ${nums[k + 1]}');
      }
    }
    return Challenge(sb.toString(), _eval(nums, ops));
  }

  /// Evaluates with proper precedence: ^ then × then + / − (left to right).
  static int _eval(List<int> nums, List<String> ops) {
    final n = [...nums];
    final o = [...ops];
    for (final group in const [
      ['^'],
      ['×'],
      ['+', '-']
    ]) {
      var i = 0;
      while (i < o.length) {
        if (group.contains(o[i])) {
          final a = n[i], b = n[i + 1];
          final v = switch (o[i]) {
            '^' => pow(a, b).toInt(),
            '×' => a * b,
            '+' => a + b,
            _ => a - b,
          };
          n[i] = v;
          n.removeAt(i + 1);
          o.removeAt(i);
        } else {
          i++;
        }
      }
    }
    return n.first;
  }
}

// ───────────────────────── Model & storage ─────────────────────────

class AlarmItem {
  final int id;
  int hour, minute;
  Level level;
  bool enabled, daily;

  AlarmItem({
    required this.id,
    required this.hour,
    required this.minute,
    required this.level,
    this.enabled = true,
    this.daily = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'hour': hour,
        'minute': minute,
        'level': level.name,
        'enabled': enabled,
        'daily': daily,
      };

  factory AlarmItem.fromJson(Map<String, dynamic> j) => AlarmItem(
        id: j['id'],
        hour: j['hour'],
        minute: j['minute'],
        level: Level.values.byName(j['level']),
        enabled: j['enabled'],
        daily: j['daily'],
      );

  String get timeText =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

class AlarmStore {
  static const _key = 'alarms';

  static Future<List<AlarmItem>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => AlarmItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<void> save(List<AlarmItem> items) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }
}

DateTime nextOccurrence(int h, int m) {
  final now = DateTime.now();
  var t = DateTime(now.year, now.month, now.day, h, m);
  if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
  return t;
}

Future<void> scheduleAlarm(AlarmItem a) async {
  await Alarm.set(
    alarmSettings: AlarmSettings(
      id: a.id,
      dateTime: nextOccurrence(a.hour, a.minute),
      assetAudioPath: 'assets/alarm.wav',
      loopAudio: true,
      vibrate: true,
      volume: 0.8,
      notificationSettings: const NotificationSettings(
        title: 'Math Alarm ⏰',
        body: 'Solve the challenge to stop the alarm!',
      ),
      androidFullScreenIntent: true,
    ),
  );
}

// ───────────────────────── App ─────────────────────────

Future<void> _openRingScreen(int id) async {
  if (ringScreenOpen) return;
  final items = await AlarmStore.load();
  final item = items.where((e) => e.id == id).firstOrNull ??
      AlarmItem(id: id, hour: 0, minute: 0, level: Level.easy);
  ringScreenOpen = true;
  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => RingScreen(alarm: item)),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Alarm.init();
  Alarm.ringStream.stream.listen((settings) => _openRingScreen(settings.id));
  runApp(const MathAlarmApp());
}

class MathAlarmApp extends StatelessWidget {
  const MathAlarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Math Alarm',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: const HomeScreen(),
    );
  }
}

// ───────────────────────── Home ─────────────────────────

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<AlarmItem> _alarms = [];

  @override
  void initState() {
    super.initState();
    _load();
    alarmsChanged.addListener(_load);
    _requestPermissions();
  }

  @override
  void dispose() {
    alarmsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _requestPermissions() async {
    await Permission.notification.request();
    await Permission.scheduleExactAlarm.request();
  }

  Future<void> _load() async {
    final items = await AlarmStore.load();
    items.sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute));
    if (mounted) setState(() => _alarms = items);
  }

  Future<void> _add() async {
    final t =
        await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t == null || !mounted) return;

    var level = Level.easy;
    var daily = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Challenge level'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<Level>(
                segments: [
                  for (final l in Level.values)
                    ButtonSegment(value: l, label: Text(l.label)),
                ],
                selected: {level},
                onSelectionChanged: (s) => set(() => level = s.first),
              ),
              const SizedBox(height: 8),
              Text(level.description, textAlign: TextAlign.center),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Repeat daily'),
                value: daily,
                onChanged: (v) => set(() => daily = v),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final item = AlarmItem(
      id: DateTime.now().millisecondsSinceEpoch % 2147483647,
      hour: t.hour,
      minute: t.minute,
      level: level,
      daily: daily,
    );
    final all = await AlarmStore.load()
      ..add(item);
    await AlarmStore.save(all);
    await scheduleAlarm(item);
    _load();
  }

  Future<void> _toggle(AlarmItem a, bool on) async {
    a.enabled = on;
    on ? await scheduleAlarm(a) : await Alarm.stop(a.id);
    await AlarmStore.save(_alarms);
    setState(() {});
  }

  Future<void> _delete(AlarmItem a) async {
    await Alarm.stop(a.id);
    _alarms.remove(a);
    await AlarmStore.save(_alarms);
    setState(() {});
  }

  void _preview(Level level) {
    ringScreenOpen = true;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RingScreen(
          alarm: AlarmItem(id: -1, hour: 0, minute: 0, level: level),
          preview: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Math Alarm'),
        actions: [
          PopupMenuButton<Level>(
            icon: const Icon(Icons.science_outlined),
            tooltip: 'Try a challenge',
            onSelected: _preview,
            itemBuilder: (_) => [
              for (final l in Level.values)
                PopupMenuItem(value: l, child: Text('Preview ${l.label}')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_alarm),
        label: const Text('Add alarm'),
      ),
      body: _alarms.isEmpty
          ? const Center(child: Text('No alarms yet. Tap “Add alarm”.'))
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: _alarms.length,
              itemBuilder: (_, i) {
                final a = _alarms[i];
                return Dismissible(
                  key: ValueKey(a.id),
                  background: Container(
                    color: Colors.red,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete),
                  ),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) => _delete(a),
                  child: ListTile(
                    title: Text(a.timeText,
                        style: const TextStyle(
                            fontSize: 38, fontWeight: FontWeight.w300)),
                    subtitle: Row(children: [
                      Chip(
                        label: Text(a.level.label),
                        backgroundColor: a.level.color.withOpacity(.25),
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 8),
                      Text(a.daily ? 'Daily' : 'Once'),
                    ]),
                    trailing: Switch(
                        value: a.enabled, onChanged: (v) => _toggle(a, v)),
                  ),
                );
              },
            ),
    );
  }
}

// ───────────────────────── Ring / challenge screen ─────────────────────────

class RingScreen extends StatefulWidget {
  final AlarmItem alarm;
  final bool preview;
  const RingScreen({super.key, required this.alarm, this.preview = false});

  @override
  State<RingScreen> createState() => _RingScreenState();
}

class _RingScreenState extends State<RingScreen> {
  static const maxAttempts = 3;
  static const punishSeconds = 30;

  final _rng = Random();
  final _player = AudioPlayer();
  final _controller = TextEditingController();
  Timer? _ticker;

  late Challenge _challenge;
  int _attempts = maxAttempts;
  late int _timeLeft;
  int _punishLeft = 0;
  String? _message;

  bool get _punishing => _punishLeft > 0;
  Level get _level => widget.alarm.level;

  @override
  void initState() {
    super.initState();
    _newRound();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    ringScreenOpen = false;
    _ticker?.cancel();
    _player.stop();
    _player.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _newRound() {
    _challenge = Challenge.generate(_level, _rng);
    _attempts = maxAttempts;
    _timeLeft = _level.seconds;
    _controller.clear();
  }

  void _tick() {
    if (!mounted) return;
    setState(() {
      if (_punishing) {
        _punishLeft--;
        if (_punishLeft <= 0) {
          _player.stop();
          _message = 'New challenge. Solve it to stop the alarm!';
          _newRound();
        }
      } else {
        _timeLeft--;
        if (_timeLeft <= 0) _startPunishment("Time's up!");
      }
    });
  }

  void _startPunishment(String reason) {
    _message = reason;
    _punishLeft = punishSeconds;
    _controller.clear();
    _player.setReleaseMode(ReleaseMode.loop);
    _player.setVolume(1.0);
    _player.play(AssetSource('annoying.wav'));
  }

  Future<void> _submit() async {
    if (_punishing) return;
    final value = int.tryParse(_controller.text.trim());
    if (value == null) return;

    if (value == _challenge.answer) {
      await _solved();
    } else {
      setState(() {
        _attempts--;
        _controller.clear();
        if (_attempts <= 0) {
          _startPunishment('Too many wrong answers!');
        } else {
          _message =
              'Wrong! $_attempts ${_attempts == 1 ? 'try' : 'tries'} left';
        }
      });
    }
  }

  Future<void> _solved() async {
    _ticker?.cancel();
    await _player.stop();
    if (!widget.preview) {
      await Alarm.stop(widget.alarm.id);
      final items = await AlarmStore.load();
      final idx = items.indexWhere((e) => e.id == widget.alarm.id);
      if (idx != -1) {
        final item = items[idx];
        if (item.daily && item.enabled) {
          await scheduleAlarm(item); // next day
        } else {
          item.enabled = false;
          await AlarmStore.save(items);
        }
        alarmsChanged.value++;
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bg = _punishing
        ? Colors.red.shade900
        : Theme.of(context).colorScheme.surface;
    final total = _level.seconds;

    return PopScope(
      canPop: widget.preview, // can't escape a real alarm
      child: Scaffold(
        backgroundColor: bg,
        appBar: widget.preview
            ? AppBar(title: const Text('Preview'), backgroundColor: bg)
            : null,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Chip(
                  label: Text('${_level.label} level'),
                  backgroundColor: _level.color.withOpacity(.3),
                ),
                const SizedBox(height: 16),
                if (_punishing) ...[
                  const Icon(Icons.warning_amber_rounded,
                      size: 72, color: Colors.white),
                  const SizedBox(height: 8),
                  Text(_message ?? '',
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  Text('Siren ends in $_punishLeft s',
                      style: const TextStyle(fontSize: 20)),
                  const SizedBox(height: 8),
                  const Text('A new challenge follows.'),
                ] else ...[
                  const Text('Solve to stop the alarm',
                      style: TextStyle(fontSize: 18)),
                  const SizedBox(height: 16),
                  FittedBox(
                    child: Text('${_challenge.text} = ?',
                        style: const TextStyle(
                            fontSize: 48, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 24),
                  LinearProgressIndicator(
                    value: _timeLeft / total,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(8),
                    color: _timeLeft <= 10 ? Colors.red : null,
                  ),
                  const SizedBox(height: 6),
                  Text('$_timeLeft s left'),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < maxAttempts; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            i < _attempts ? Icons.favorite : Icons.heart_broken,
                            color:
                                i < _attempts ? Colors.redAccent : Colors.grey,
                          ),
                        ),
                    ],
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 8),
                    Text(_message!,
                        style: const TextStyle(color: Colors.amber)),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    controller: _controller,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 32),
                    keyboardType:
                        const TextInputType.numberWithOptions(signed: true),
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: 'Your answer',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _submit,
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('Submit', style: TextStyle(fontSize: 20)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
