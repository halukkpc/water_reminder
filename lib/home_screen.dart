import 'package:flutter/material.dart';
import 'package:workmanager/workmanager.dart';
import 'main.dart' show rescheduleTaskName;
import 'notification_service.dart';
import 'settings_service.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _intervalController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 22, minute: 0);
  bool _isEnabled = false;
  bool _isLoading = true;
  bool _isSaving = false;
  String _intervalUnit = 'dakika';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _intervalController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final s = await SettingsService.loadSettings();
    final minutes = s['intervalMinutes'] as int;
    final enabled = s['enabled'] as bool;

    if (enabled) {
      await _registerRescheduleTask();
    }

    setState(() {
      if (minutes % 60 == 0 && minutes >= 60) {
        _intervalUnit = 'saat';
        _intervalController.text = (minutes ~/ 60).toString();
      } else {
        _intervalUnit = 'dakika';
        _intervalController.text = minutes.toString();
      }
      _startTime =
          TimeOfDay(hour: s['startHour'] as int, minute: s['startMinute'] as int);
      _endTime =
          TimeOfDay(hour: s['endHour'] as int, minute: s['endMinute'] as int);
      _isEnabled = enabled;
      _isLoading = false;
    });
  }

  int get _intervalInMinutes {
    final value = int.tryParse(_intervalController.text) ?? 60;
    return _intervalUnit == 'saat' ? value * 60 : value;
  }

  int get _dailyReminderCount {
    final startMins = _startTime.hour * 60 + _startTime.minute;
    final endMins = _endTime.hour * 60 + _endTime.minute;
    final windowMins = endMins - startMins;
    final interval = _intervalInMinutes;
    if (windowMins <= 0 || interval <= 0) return 0;
    return (windowMins / interval).floor();
  }

  Future<void> _registerRescheduleTask() async {
    await Workmanager().registerPeriodicTask(
      rescheduleTaskName,
      rescheduleTaskName,
      frequency: const Duration(hours: 12),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.notRequired),
    );
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppTheme.primaryBlue,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _toggleReminders(bool enable) async {
    if (_isSaving) return;

    if (enable) {
      if (!_formKey.currentState!.validate()) return;

      final startMins = _startTime.hour * 60 + _startTime.minute;
      final endMins = _endTime.hour * 60 + _endTime.minute;
      if (endMins <= startMins) {
        _showSnackBar('Bitiş saati, başlangıç saatinden sonra olmalı.',
            isError: true);
        return;
      }

      setState(() => _isSaving = true);

      final granted = await NotificationService.requestPermission();
      if (!granted) {
        setState(() => _isSaving = false);
        _showSnackBar('Bildirim izni gerekiyor.', isError: true);
        return;
      }

      final canExact = await NotificationService.canScheduleExact();
      if (!canExact) {
        await NotificationService.requestExactAlarmPermission();
      }

      await NotificationService.scheduleReminders(
        intervalMinutes: _intervalInMinutes,
        startHour: _startTime.hour,
        startMinute: _startTime.minute,
        endHour: _endTime.hour,
        endMinute: _endTime.minute,
      );

      await _registerRescheduleTask();
    } else {
      setState(() => _isSaving = true);
      await NotificationService.cancelAll();
      await Workmanager().cancelByUniqueName(rescheduleTaskName);
    }

    await SettingsService.saveSettings(
      intervalMinutes: _intervalInMinutes,
      startHour: _startTime.hour,
      startMinute: _startTime.minute,
      endHour: _endTime.hour,
      endMinute: _endTime.minute,
      enabled: enable,
    );

    setState(() {
      _isEnabled = enable;
      _isSaving = false;
    });

    _showSnackBar(
      enable ? 'Hatırlatıcılar ayarlandı!' : 'Hatırlatıcılar durduruldu.',
      isError: false,
    );
  }

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? Colors.red[400] : AppTheme.deepBlue,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.primaryBlue),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                _buildHeader(),
                const SizedBox(height: 28),
                _buildIntervalCard(),
                const SizedBox(height: 16),
                _buildTimeRangeCard(),
                const SizedBox(height: 16),
                _buildSummaryCard(),
                const SizedBox(height: 28),
                _buildToggleButton(),
                const SizedBox(height: 12),
                _buildSoundSettingsButton(),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primaryBlue, AppTheme.accentBlue],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryBlue.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(
            Icons.water_drop,
            color: Colors.white,
            size: 30,
          ),
        ),
        const SizedBox(width: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Su Hatırlatıcısı',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.deepBlue,
                  ),
            ),
            Text(
              'Her gün hidrate kal',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey[500],
                  ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIntervalCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cardTitle(Icons.timer_outlined, 'Hatırlatma Aralığı'),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _intervalController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Her',
                      hintText: '60',
                      contentPadding: EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      if (n == null || n <= 0) {
                        return 'Pozitif bir sayı girin';
                      }
                      final mins =
                          _intervalUnit == 'saat' ? n * 60 : n;
                      if (mins < 15) return 'Min. 15 dakika';
                      if (mins > 480) return 'Maks. 8 saat';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                        color: AppTheme.lightBlue, width: 1.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _intervalUnit,
                      items: const [
                        DropdownMenuItem(
                            value: 'dakika',
                            child: Text('dakika')),
                        DropdownMenuItem(
                            value: 'saat', child: Text('saat')),
                      ],
                      onChanged: (v) {
                        setState(() => _intervalUnit = v!);
                      },
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeRangeCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cardTitle(Icons.schedule, 'Aktif Saatler'),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                    child: _timeButton('Başlangıç', _startTime, true)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(Icons.arrow_forward,
                      color: AppTheme.primaryBlue.withValues(alpha: 0.6),
                      size: 18),
                ),
                Expanded(
                    child: _timeButton('Bitiş', _endTime, false)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _timeButton(String label, TimeOfDay time, bool isStart) {
    return InkWell(
      onTap: () => _pickTime(isStart),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: AppTheme.lightBlue,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: AppTheme.primaryBlue.withValues(alpha: 0.25), width: 1.5),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              time.format(context),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppTheme.deepBlue,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard() {
    final count = _dailyReminderCount;
    final hasValidInterval = int.tryParse(_intervalController.text) != null &&
        int.parse(_intervalController.text) > 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryBlue, AppTheme.accentBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryBlue.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.water_drop,
                color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              hasValidInterval && count > 0
                  ? 'Günde $count hatırlatma alacaksın'
                  : 'Ayarları girerek başla',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$count/gün',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildToggleButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: _isSaving ? null : () => _toggleReminders(!_isEnabled),
        icon: _isSaving
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Icon(_isEnabled
                ? Icons.notifications_off
                : Icons.notifications_active),
        label: Text(
          _isSaving
              ? 'İşleniyor...'
              : _isEnabled
                  ? 'Hatırlatıcıları Durdur'
                  : 'Hatırlatıcıları Başlat',
          style: const TextStyle(
              fontSize: 16, fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor:
              _isEnabled ? Colors.red[400] : AppTheme.primaryBlue,
          disabledBackgroundColor: Colors.grey[300],
        ),
      ),
    );
  }

  Widget _buildSoundSettingsButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: NotificationService.openNotificationChannelSettings,
        icon: const Icon(Icons.volume_up_outlined),
        label: const Text('Bildirim Sesini Değiştir'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.primaryBlue,
          side: const BorderSide(color: AppTheme.primaryBlue),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _cardTitle(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.primaryBlue, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppTheme.deepBlue,
              ),
        ),
      ],
    );
  }
}
