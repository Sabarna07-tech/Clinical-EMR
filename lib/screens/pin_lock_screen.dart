import 'package:flutter/material.dart';
import '../services/security_service.dart';
import '../services/database_helper.dart';
import 'home_screen.dart';
import 'doctor_onboarding_screen.dart';

class PinLockScreen extends StatefulWidget {
  final bool isSettingPin;

  const PinLockScreen({Key? key, this.isSettingPin = false}) : super(key: key);

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  String _pin = '';
  final int _pinLength = 4;
  bool _isCheckingBiometrics = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isSettingPin) {
      _checkBiometrics();
    }
  }

  Future<void> _checkBiometrics() async {
    setState(() {
      _isCheckingBiometrics = true;
    });
    
    final authenticated = await SecurityService.verifyBiometrics();
    
    if (authenticated && mounted) {
      await _navigateNext();
    } else {
      if (mounted) {
        setState(() {
          _isCheckingBiometrics = false;
        });
      }
    }
  }

  Future<void> _navigateNext() async {
    final doctor = await DatabaseHelper.instance.getActiveDoctor();
    if (!mounted) return;
    
    if (doctor == null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const DoctorOnboardingScreen()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  void _onKeyPress(String value) {
    if (_pin.length < _pinLength) {
      setState(() {
        _pin += value;
      });

      if (_pin.length == _pinLength) {
        _submitPin();
      }
    }
  }

  void _onDelete() {
    if (_pin.isNotEmpty) {
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
      });
    }
  }

  Future<void> _submitPin() async {
    if (widget.isSettingPin) {
      await SecurityService.setPin(_pin);
      if (mounted) {
        await _navigateNext();
      }
    } else {
      final isValid = await SecurityService.verifyPin(_pin);
      if (isValid) {
        if (mounted) {
          await _navigateNext();
        }
      } else {
        setState(() {
          _pin = '';
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Incorrect PIN. Try again.')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.teal,
      body: SafeArea(
        child: _isCheckingBiometrics 
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.fingerprint, size: 80, color: Colors.white),
                  SizedBox(height: 24),
                  Text(
                    'Waiting for Biometrics...',
                    style: TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ],
              ),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock, size: 80, color: Colors.white),
                const SizedBox(height: 24),
                Text(
                  widget.isSettingPin ? 'Set Your App PIN' : 'Enter App PIN',
                  style: const TextStyle(
                    fontSize: 24,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    _pinLength,
                    (index) => Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: index < _pin.length
                            ? Colors.white
                            : Colors.white.withOpacity(0.3),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 48),
                _buildNumberPad(),
                if (!widget.isSettingPin) ...[
                  const SizedBox(height: 24),
                  TextButton.icon(
                    onPressed: _checkBiometrics,
                    icon: const Icon(Icons.fingerprint, color: Colors.white),
                    label: const Text(
                      'Use Biometrics',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ],
            ),
      ),
    );
  }

  Widget _buildNumberPad() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 48),
      child: Column(
        children: [
          _buildNumberRow(['1', '2', '3']),
          const SizedBox(height: 16),
          _buildNumberRow(['4', '5', '6']),
          const SizedBox(height: 16),
          _buildNumberRow(['7', '8', '9']),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(width: 72), // Empty space for alignment
              _buildNumberButton('0'),
              _buildDeleteButton(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNumberRow(List<String> numbers) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: numbers.map((n) => _buildNumberButton(n)).toList(),
    );
  }

  Widget _buildNumberButton(String number) {
    return InkWell(
      onTap: () => _onKeyPress(number),
      customBorder: const CircleBorder(),
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withOpacity(0.5), width: 1),
        ),
        child: Text(
          number,
          style: const TextStyle(fontSize: 28, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildDeleteButton() {
    return InkWell(
      onTap: _onDelete,
      customBorder: const CircleBorder(),
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        child: const Icon(Icons.backspace, color: Colors.white, size: 28),
      ),
    );
  }
}
