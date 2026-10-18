/// Auth gate — shown only when Supabase is configured.
/// Sign up / Sign in / Password reset via Supabase Auth. After sign-up,
/// salary setup runs before Home (onboarding: sign up -> salary setup ->
/// Home). Local-only mode skips this screen entirely.
library;

import 'package:flutter/material.dart';

import '../format/rupiah.dart';
import '../models.dart';
import '../qris_parser.dart';
import '../services/supabase_service.dart';
import '../store.dart';
import '../theme.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isSignUp = false;
  bool _busy = false;
  bool _needsSalarySetup = false;

  final _salaryCtrl = TextEditingController();
  final _needsCtrl = TextEditingController(text: '50');
  final _wantsCtrl = TextEditingController(text: '30');
  final _savingsCtrl = TextEditingController(text: '20');

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _salaryCtrl.dispose();
    _needsCtrl.dispose();
    _wantsCtrl.dispose();
    _savingsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final svc = SupabaseService.instance;
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@') || password.length < 6) {
      showToast(context, 'Email tidak valid atau password < 6 karakter.',
          isError: true);
      return;
    }
    setState(() => _busy = true);
    final err = _isSignUp
        ? await svc.signUp(email, password)
        : await svc.signIn(email, password);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      showToast(context, err, isError: true);
      return;
    }
    if (_isSignUp) {
      showToast(context,
          'Akun dibuat. Cek email untuk verifikasi (jika diminta), lalu atur gaji.');
    }
    final state = AppState.instance;
    if (state.salary.salary <= 0) {
      setState(() => _needsSalarySetup = true);
    } else {
      widget.onDone();
    }
  }

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      showToast(context, 'Isi email dulu untuk reset password.',
          isError: true);
      return;
    }
    final err =
        await SupabaseService.instance.resetPassword(email);
    if (!mounted) return;
    if (err != null) {
      showToast(context, err, isError: true);
    } else {
      showToast(context, 'Email reset password dikirim ke $email.');
    }
  }

  Future<void> _saveSalarySetup() async {
    final splits = {
      'Needs': double.tryParse(_needsCtrl.text) ?? 0,
      'Wants': double.tryParse(_wantsCtrl.text) ?? 0,
      'Savings': double.tryParse(_savingsCtrl.text) ?? 0,
    };
    final v = validateSplit(splits);
    if (!v.valid) {
      showToast(context, v.error, isError: true);
      return;
    }
    await AppState.instance.saveSalary(SalaryConfig(
      salary: parseRupiah(_salaryCtrl.text).toDouble(),
      payday: 1,
      splits: {
        'Needs': v.splits['Needs']!.toInt(),
        'Wants': v.splits['Wants']!.toInt(),
        'Savings': v.splits['Savings']!.toInt(),
      },
      goalName: '',
      goalTarget: 0,
      goalSaved: 0,
      goalDeadline: '',
    ));
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    if (_needsSalarySetup) {
      return Scaffold(
        appBar: AppBar(title: const Text('Atur gaji')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Satu langkah lagi: bagi gajimu supaya batas bulanan bisa dihitung.',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _salaryCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: const [ThousandSeparatorInputFormatter()],
                decoration: const InputDecoration(
                    labelText: 'Gaji bersih per bulan (Rp)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                      child: TextField(
                    controller: _needsCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Needs %'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(
                      child: TextField(
                    controller: _wantsCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Wants %'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(
                      child: TextField(
                    controller: _savingsCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Savings %'),
                  )),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saveSalarySetup,
                child: const Text('Simpan & lanjut ke Home'),
              ),
              TextButton(
                onPressed: widget.onDone,
                child: const Text('Lewati dulu'),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('QRIS Ledger')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isSignUp ? 'Buat akun' : 'Masuk',
              style: const TextStyle(
                  fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Akunmu sendiri — datamu terisolasi per akun (RLS). '
              'Tanpa login bank, tanpa auto-pay.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_busy
                  ? 'Memproses…'
                  : (_isSignUp ? 'Daftar' : 'Masuk')),
            ),
            TextButton(
              onPressed: () => setState(() => _isSignUp = !_isSignUp),
              child: Text(_isSignUp
                  ? 'Sudah punya akun? Masuk'
                  : 'Belum punya akun? Daftar'),
            ),
            TextButton(
              onPressed: _reset,
              child: const Text('Lupa password — kirim email reset'),
            ),
          ],
        ),
      ),
    );
  }
}
