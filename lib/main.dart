import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torch_light/torch_light.dart';
import 'package:vibration/vibration.dart';

void main() {
  runApp(const PurgeCalculatorApp());
}

class PurgeCalculatorApp extends StatelessWidget {
  const PurgeCalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = GoogleFonts.spaceGroteskTextTheme(
      ThemeData.dark(useMaterial3: true).textTheme,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Аргон: калькулятор продувки и таймер',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF080808),
        textTheme: textTheme,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38D9A9),
          secondary: Color(0xFF6BF0FF),
          surface: Color(0xFF131313),
        ),
      ),
      home: const PurgeCalculatorPage(),
    );
  }
}

class PurgeCalculatorPage extends StatefulWidget {
  const PurgeCalculatorPage({super.key});

  @override
  State<PurgeCalculatorPage> createState() => _PurgeCalculatorPageState();
}

class _PurgeCalculatorPageState extends State<PurgeCalculatorPage> {
  static const _soundEnabledKey = 'timer_sound_enabled';
  static const _vibrationEnabledKey = 'timer_vibration_enabled';
  static const _flashEnabledKey = 'timer_flash_enabled';

  final TextEditingController _diameterController = TextEditingController();
  final TextEditingController _lengthController = TextEditingController();
  final TextEditingController _exchangeController = TextEditingController();
  final TextEditingController _flowController = TextEditingController();

  String _timeResult = '—';
  double? _calculatedMinutes;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;
  bool _flashEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadTimerSettings();
  }

  @override
  void dispose() {
    _diameterController.dispose();
    _lengthController.dispose();
    _exchangeController.dispose();
    _flowController.dispose();
    super.dispose();
  }

  Future<void> _loadTimerSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) {
      return;
    }

    setState(() {
      _soundEnabled = prefs.getBool(_soundEnabledKey) ?? true;
      _vibrationEnabled = prefs.getBool(_vibrationEnabledKey) ?? true;
      _flashEnabled = prefs.getBool(_flashEnabledKey) ?? true;
    });
  }

  Future<void> _persistTimerSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_soundEnabledKey, _soundEnabled);
    await prefs.setBool(_vibrationEnabledKey, _vibrationEnabled);
    await prefs.setBool(_flashEnabledKey, _flashEnabled);
  }

  double? _parsePositive(TextEditingController controller) {
    final raw = controller.text.trim();
    if (raw.isEmpty) {
      return null;
    }

    final value = double.tryParse(raw.replaceAll(',', '.'));
    if (value == null || value <= 0) {
      return double.nan;
    }
    return value;
  }

  String _formatValue(double value) {
    final fixed = value.toStringAsFixed(4);
    return fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFFAA2A2A),
        ),
      );
  }

  void _calculate() {
    final diameter = _parsePositive(_diameterController);
    final length = _parsePositive(_lengthController);
    final exchange = _parsePositive(_exchangeController);
    final flow = _parsePositive(_flowController);

    final values = <double?>[diameter, length, exchange, flow];
    final filled = values.where((value) => value != null).length;

    if (values.any((value) => value?.isNaN ?? false)) {
      _showError('Все введённые значения должны быть положительными числами.');
      return;
    }

    if (filled != 4) {
      _showError('Введите диаметр, длину, кратность и скорость продувки.');
      return;
    }

    final volumeM3 = (math.pi / 4) * math.pow(diameter! / 1000, 2) * length!;
    final volumeLiters = volumeM3 * 1000;
    final result = (volumeLiters * exchange!) / flow!;

    setState(() {
      _timeResult = _formatValue(result);
      _calculatedMinutes = result;
    });
  }

  void _reset() {
    setState(() {
      _diameterController.clear();
      _lengthController.clear();
      _exchangeController.clear();
      _flowController.clear();
      _timeResult = '—';
      _calculatedMinutes = null;
    });
  }

  void _startTimer() {
    if (_calculatedMinutes == null || _calculatedMinutes! <= 0) {
      _showError('Сначала выполните расчёт времени.');
      return;
    }

    final minutes = _calculatedMinutes!;

    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => PurgeTimerPage(
              minutes: minutes,
              soundEnabled: _soundEnabled,
              vibrationEnabled: _vibrationEnabled,
              flashEnabled: _flashEnabled,
            ),
          ),
        )
        .then((_) {
          if (!mounted) {
            return;
          }

          setState(() {
            _calculatedMinutes = null;
          });
        });
  }

  Future<void> _showSettingsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void updateSetting(void Function() callback) {
              setState(callback);
              setSheetState(() {});
              unawaited(_persistTimerSettings());
            }

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Настройки таймера',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Выберите, какие сигналы должны срабатывать после окончания таймера.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    _settingsTile(
                      context: context,
                      icon: Icons.vibration_rounded,
                      title: 'Вибрация',
                      value: _vibrationEnabled,
                      onChanged: (value) {
                        updateSetting(() => _vibrationEnabled = value);
                      },
                    ),
                    _settingsTile(
                      context: context,
                      icon: Icons.music_note_rounded,
                      title: 'Звук',
                      value: _soundEnabled,
                      onChanged: (value) {
                        updateSetting(() => _soundEnabled = value);
                      },
                    ),
                    _settingsTile(
                      context: context,
                      icon: Icons.flashlight_on_rounded,
                      title: 'Вспышка',
                      value: _flashEnabled,
                      onChanged: (value) {
                        updateSetting(() => _flashEnabled = value);
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF050505), Color(0xFF111111), Color(0xFF050505)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Калькулятор задувки аргона',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton.filledTonal(
                        onPressed: _showSettingsSheet,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF151515),
                          foregroundColor: const Color(0xFF6BF0FF),
                        ),
                        tooltip: 'Настройки сигналов',
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _inputTile(
                      icon: Icons.straighten,
                      title: 'Диаметр трубы',
                      subtitle: 'Миллиметры (мм)',
                      controller: _diameterController,
                    ),
                    _inputTile(
                      icon: Icons.swap_horiz,
                      title: 'Длина трубы',
                      subtitle: 'Метры (м)',
                      controller: _lengthController,
                    ),
                    _inputTile(
                      icon: Icons.repeat,
                      title: 'Кратность обмена',
                      subtitle: 'A (обычно 3-5)',
                      controller: _exchangeController,
                    ),
                    _inputTile(
                      icon: Icons.air,
                      title: 'Скорость продувки',
                      subtitle: 'Литры в минуту (л/мин)',
                      controller: _flowController,
                    ),
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111111),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF38D9A9),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A1A1A),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.timer,
                              color: Color(0xFF38D9A9),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Итоговое время очистки',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Минуты (min)',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: Colors.white54),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            constraints: const BoxConstraints(minWidth: 130),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF181818),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFF2E5C4F),
                              ),
                            ),
                            child: Text(
                              _timeResult,
                              textAlign: TextAlign.right,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: const Color(0xFF9AF0D2),
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_calculatedMinutes != null) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _startTimer,
                          icon: const Icon(Icons.play_arrow_rounded),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF6BF0FF),
                            foregroundColor: const Color(0xFF051215),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          label: const Text('Старт'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: _calculate,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF38D9A9),
                              foregroundColor: const Color(0xFF06130F),
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              textStyle: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            child: const Text('Вычислить'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _reset,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF6BF0FF)),
                              foregroundColor: const Color(0xFFB6FAFF),
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              textStyle: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            child: const Text('Сбросить'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Введите диаметр, длину, кратность обмена и расход аргона в л/мин. Время рассчитывается как итоговый результат.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _inputTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required TextEditingController controller,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A1A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: const Color(0xFF6BF0FF)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: Colors.white54),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 130,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                hintText: '0',
                filled: true,
                fillColor: const Color(0xFF181818),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF303030)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFF38D9A9),
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingsTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF181818),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF262626)),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        activeColor: const Color(0xFF38D9A9),
        inactiveThumbColor: Colors.white70,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        title: Row(
          children: [
            Icon(icon, color: const Color(0xFF6BF0FF)),
            const SizedBox(width: 12),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class PurgeTimerPage extends StatefulWidget {
  const PurgeTimerPage({
    super.key,
    required this.minutes,
    required this.soundEnabled,
    required this.vibrationEnabled,
    required this.flashEnabled,
  });

  final double minutes;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final bool flashEnabled;

  @override
  State<PurgeTimerPage> createState() => _PurgeTimerPageState();
}

class _PurgeTimerPageState extends State<PurgeTimerPage>
    with WidgetsBindingObserver {
  Timer? _timer;
  final AudioPlayer _audioPlayer = AudioPlayer();
  AppLifecycleState _appLifecycleState = AppLifecycleState.resumed;

  late int _totalSeconds;
  late int _remainingSeconds;
  late DateTime _endsAt;

  bool _completionTriggered = false;
  bool _showFlashOverlay = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _totalSeconds = math.max(1, (widget.minutes * 60).round());
    _remainingSeconds = _totalSeconds;
    _endsAt = DateTime.now().add(Duration(seconds: _totalSeconds));
    _syncTimerState();
    _startTicker();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appLifecycleState = state;

    if (state == AppLifecycleState.resumed) {
      _syncTimerState(forceSetState: true);
      _startTicker();
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (_syncTimerState(forceSetState: true)) {
        timer.cancel();
      }
    });
  }

  bool _syncTimerState({bool forceSetState = false}) {
    final now = DateTime.now();
    final secondsLeft = _endsAt.difference(now).inSeconds;
    final nextRemaining = math.max(0, secondsLeft);
    final finished = nextRemaining == 0;

    if (forceSetState || nextRemaining != _remainingSeconds) {
      if (mounted) {
        setState(() {
          _remainingSeconds = nextRemaining;
        });
      } else {
        _remainingSeconds = nextRemaining;
      }
    }

    if (finished) {
      unawaited(_onTimerCompleted());
    }

    return finished;
  }

  bool get _isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _onTimerCompleted() async {
    if (_completionTriggered) {
      return;
    }

    _completionTriggered = true;
    final isForeground = _appLifecycleState == AppLifecycleState.resumed;
    final tasks = <Future<void>>[];

    if (isForeground && widget.soundEnabled) {
      tasks.add(_playCompletionSound());
    }
    if (isForeground && widget.vibrationEnabled) {
      tasks.add(_triggerVibration());
    }
    if (isForeground && widget.flashEnabled) {
      tasks.add(_triggerFlash());
    }

    if (tasks.isNotEmpty) {
      await Future.wait<void>(tasks);
    }
  }

  Future<void> _playCompletionSound() async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(AssetSource('sound.mp3'));
    } catch (_) {
      // Ignore missing audio support and asset playback issues.
    }
  }

  Future<void> _triggerVibration() async {
    if (!_isMobilePlatform) {
      return;
    }

    try {
      final canVibrate = await Vibration.hasVibrator();
      if (!canVibrate) {
        return;
      }
      await Vibration.vibrate(pattern: [0, 300, 120, 300, 120, 450]);
    } catch (_) {
      // Ignore unsupported platforms and missing plugin implementations.
    }
  }

  Future<void> _triggerFlash() async {
    await _flashScreen();
    await _blinkTorch();
  }

  Future<void> _flashScreen() async {
    if (!mounted) {
      return;
    }

    setState(() => _showFlashOverlay = true);
    await Future<void>.delayed(const Duration(milliseconds: 170));
    if (!mounted) {
      return;
    }

    setState(() => _showFlashOverlay = false);
    await Future<void>.delayed(const Duration(milliseconds: 130));
    if (!mounted) {
      return;
    }

    setState(() => _showFlashOverlay = true);
    await Future<void>.delayed(const Duration(milliseconds: 170));
    if (!mounted) {
      return;
    }

    setState(() => _showFlashOverlay = false);
  }

  Future<void> _blinkTorch() async {
    if (!_isMobilePlatform) {
      return;
    }

    try {
      for (var i = 0; i < 2; i++) {
        await TorchLight.enableTorch();
        await Future<void>.delayed(const Duration(milliseconds: 170));
        await TorchLight.disableTorch();
        await Future<void>.delayed(const Duration(milliseconds: 130));
      }
    } catch (_) {
      // Ignore if torch is unavailable, permission is denied, or plugin is missing.
    }
  }

  String _formatClock(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final restSeconds = (seconds % 60).toString().padLeft(2, '0');

    if (hours > 0) {
      return '$hours:$minutes:$restSeconds';
    }

    return '$minutes:$restSeconds';
  }

  double get _progress {
    final elapsedSeconds = (_totalSeconds - _remainingSeconds).clamp(
      0,
      _totalSeconds,
    );
    return elapsedSeconds / _totalSeconds;
  }

  @override
  Widget build(BuildContext context) {
    final isFinished = _remainingSeconds == 0;

    return Scaffold(
      backgroundColor: const Color(0xFF070707),
      appBar: AppBar(
        title: const Text('Таймер задувки аргона'),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Оставшееся время',
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: 18),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: _progress),
                    duration: const Duration(milliseconds: 180),
                    builder: (context, animatedProgress, _) {
                      return SizedBox(
                        width: 250,
                        height: 250,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 230,
                              height: 230,
                              child: CircularProgressIndicator(
                                value: animatedProgress,
                                strokeWidth: 12,
                                backgroundColor: const Color(0xFF1D1D1D),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFF38D9A9),
                                ),
                              ),
                            ),
                            Container(
                              width: 185,
                              height: 185,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F0F0F),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFF232323),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _formatClock(_remainingSeconds),
                                style: Theme.of(context).textTheme.displaySmall
                                    ?.copyWith(
                                      color: const Color(0xFF9AF0D2),
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: _progress),
                    duration: const Duration(milliseconds: 180),
                    builder: (context, animatedProgress, _) {
                      return Text(
                        '${(animatedProgress * 100).toStringAsFixed(0)}%',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: const Color(0xFF6BF0FF),
                              fontWeight: FontWeight.w600,
                            ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    isFinished ? 'Продувка завершена' : 'Таймер запущен',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: isFinished
                          ? const Color(0xFF6BF0FF)
                          : Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _showFlashOverlay ? 0.92 : 0,
              duration: const Duration(milliseconds: 120),
              child: Container(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
