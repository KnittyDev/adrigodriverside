import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login_page.dart';
import 'homepage.dart';
import 'verification_pending_page.dart';
import 'banking_info_page.dart';
import 'vehicle_info_page.dart';
import 'document_verification_page.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final SupabaseClient _supabase = Supabase.instance.client;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _checkAuthState();
  }

  Future<void> _checkAuthState() async {
    setState(() {
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return StreamBuilder<AuthState>(
      stream: _supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final session = snapshot.data!.session;
          if (session != null) {
            // User is authenticated, check verification status
            return const _VerificationChecker();
          }
        }
        return const LoginPage();
      },
    );
  }
}

class _VerificationChecker extends StatefulWidget {
  const _VerificationChecker();

  @override
  State<_VerificationChecker> createState() => _VerificationCheckerState();
}

class _VerificationCheckerState extends State<_VerificationChecker> {
  final SupabaseClient _supabase = Supabase.instance.client;
  bool _isLoading = true;
  String? _verificationStatus;
  bool _hasBankingInfo = false;
  bool _hasVehicleInfo = false;
  bool _hasDocuments = false;

  @override
  void initState() {
    super.initState();
    _checkVerificationStatus();
  }

  Future<void> _checkVerificationStatus() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user != null) {
        final profile = await _supabase
            .from('profiles')
            .select('verification_status, role, iban, bank_name, account_holder, vehicle_make, vehicle_plate, vehicle_color, id_card_url, driver_license_url')
            .eq('id', user.id)
            .single();

        if (mounted) {
          final iban = profile['iban'];
          final bankName = profile['bank_name'];
          final accountHolder = profile['account_holder'];
          final vehicleMake = profile['vehicle_make'];
          final vehiclePlate = profile['vehicle_plate'];
          final vehicleColor = profile['vehicle_color'];
          final idCardUrl = profile['id_card_url'];
          final driverLicenseUrl = profile['driver_license_url'];
          
          setState(() {
            _verificationStatus = profile['verification_status'] ?? 'pending';
            _hasBankingInfo = iban != null && iban.isNotEmpty && 
                             bankName != null && bankName.isNotEmpty && 
                             accountHolder != null && accountHolder.isNotEmpty;
            _hasVehicleInfo = vehicleMake != null && vehicleMake.isNotEmpty &&
                             vehiclePlate != null && vehiclePlate.isNotEmpty &&
                             vehicleColor != null && vehicleColor.isNotEmpty;
            _hasDocuments = idCardUrl != null && idCardUrl.isNotEmpty &&
                           driverLicenseUrl != null && driverLicenseUrl.isNotEmpty;
            _isLoading = false;
          });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // Both riders and drivers need to complete the same onboarding process:
    // banking info -> vehicle info -> documents
    
    // Check in order: banking info -> vehicle info -> documents
    if (!_hasBankingInfo) {
      return const BankingInfoPage();
    }
    if (!_hasVehicleInfo) {
      return const VehicleInfoPage();
    }
    if (!_hasDocuments) {
      return const DocumentVerificationPage();
    }
    
    // All info is complete, check verification status
    // Must be approved to use the app (for both riders and drivers)
    if (_verificationStatus == 'approved') {
      return const HomePage();
    } else {
      // Documents submitted but not approved yet
      return const VerificationPendingPage();
    }
  }
}
