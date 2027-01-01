import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.home});
  final Widget home;

  @override
  Widget build(BuildContext context) {
    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (client.auth.currentSession != null) return home;
        return const AuthScreen();
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  bool _isSignUp = true;
  String _countryCode = '+971';
  bool _otpSent = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  String get _phoneNumber => '$_countryCode${_phone.text.trim().replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+'), '')}';

  Future<void> _sendOtp() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: _phoneNumber,
        shouldCreateUser: _isSignUp,
        data: _isSignUp ? {'display_name': _name.text.trim()} : null,
      );
      if (!mounted) return;
      setState(() => _otpSent = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('SMS OTP sent. Apna phone verify karein.')),
      );
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('OTP send nahi hua: $error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyOtp() async {
    final token = _otp.text.trim();
    if (token.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('SMS mein aaya hua OTP enter karein.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: _phoneNumber,
        token: token,
        type: OtpType.sms,
      );
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Phone verify nahi hua: $error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.graphic_eq, size: 64, color: Color(0xFF873E9B)),
                  const SizedBox(height: 12),
                  const Text('JIMY LIVE', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    _otpSent ? 'Verify your mobile number' : (_isSignUp ? 'Create your account' : 'Welcome back'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 28),
                  if (_isSignUp && !_otpSent) ...[
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Display name', border: OutlineInputBorder()),
                      validator: (value) => value == null || value.trim().isEmpty ? 'Enter your name' : null,
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 142,
                        child: DropdownButtonFormField<String>(
                          value: _countryCode,
                          decoration: const InputDecoration(
                            labelText: 'Country',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 16),
                          ),
                          items: const [
                            DropdownMenuItem(value: '+971', child: Text('UAE (+971)')),
                            DropdownMenuItem(value: '+92', child: Text('Pakistan (+92)')),
                            DropdownMenuItem(value: '+91', child: Text('India (+91)')),
                            DropdownMenuItem(value: '+966', child: Text('Saudi (+966)')),
                          ],
                          onChanged: _otpSent ? null : (value) {
                            if (value != null) setState(() => _countryCode = value);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _phone,
                          enabled: !_otpSent,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            hintText: '5XXXXXXXX',
                            helperText: 'Country code auto add hoga',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final digits = (value ?? '').replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+'), '');
                            if (digits.length < 7 || digits.length > 12) {
                              return 'Valid mobile number enter karein';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  if (_otpSent) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _otp,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        labelText: 'SMS OTP',
                        hintText: 'Enter verification code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : (_otpSent ? _verifyOtp : _sendOtp),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_otpSent ? 'Verify and continue' : (_isSignUp ? 'Create account with mobile' : 'Send login OTP')),
                    ),
                  ),
                  if (_otpSent)
                    TextButton(
                      onPressed: _busy ? null : () => setState(() { _otpSent = false; _otp.clear(); }),
                      child: const Text('Change mobile number'),
                    )
                  else
                    TextButton(
                      onPressed: _busy ? null : () => setState(() => _isSignUp = !_isSignUp),
                      child: Text(_isSignUp ? 'Already have an account? Log in' : 'New here? Create an account'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
