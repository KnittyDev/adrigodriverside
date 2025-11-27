import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:introduction_screen/introduction_screen.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:easy_localization/easy_localization.dart';
import 'auth_wrapper.dart';
import 'location_service.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  String? _selectedLanguage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSavedLanguage();
      // Request notification permission on first page load
      _requestNotificationPermission();
    });
  }

  Future<void> _loadSavedLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLocaleCode = prefs.getString('selected_locale');
    if (savedLocaleCode != null) {
      if (mounted) {
        setState(() {
          _selectedLanguage = savedLocaleCode;
        });
      }
    } else {
      // Default to current locale if no saved language
      if (mounted) {
        final currentLocale = context.locale;
        setState(() {
          if (currentLocale.countryCode != null) {
            _selectedLanguage = '${currentLocale.languageCode}_${currentLocale.countryCode}';
          } else {
            _selectedLanguage = currentLocale.languageCode;
          }
        });
      }
    }
  }

  Future<void> _requestNotificationPermission() async {
    if (Platform.isAndroid || Platform.isIOS) {
      await Permission.notification.request();
    }
  }

  Future<void> _requestLocationPermission() async {
    if (Platform.isAndroid) {
      await Permission.location.request();
      await Permission.locationAlways.request();
    } else if (Platform.isIOS) {
      await Permission.locationWhenInUse.request();
      await Permission.locationAlways.request();
    }
  }

  Future<void> _requestBatteryOptimization() async {
    if (Platform.isAndroid) {
      // For Android, open battery optimization settings
      // The user needs to manually disable battery optimization
      try {
        final status = await Permission.ignoreBatteryOptimizations.status;
        if (!status.isGranted) {
          await Permission.ignoreBatteryOptimizations.request();
        }
        // Mark as completed (user will be directed to settings)
        final locationService = LocationService();
        await locationService.markBatteryOptimizationDisabled();
      } catch (e) {
        // If permission request fails, open app settings
        await openAppSettings();
      }
    } else if (Platform.isIOS) {
      // iOS doesn't have battery optimization, but we can check for background refresh
      // This is handled automatically by the system
    }
  }

  Future<void> _saveLanguageAndComplete() async {
    final prefs = await SharedPreferences.getInstance();
    
    // Save selected language
    if (_selectedLanguage != null) {
      await prefs.setString('selected_locale', _selectedLanguage!);
      
      // Update app locale
      if (_selectedLanguage!.contains('_')) {
        final parts = _selectedLanguage!.split('_');
        await context.setLocale(Locale(parts[0], parts[1]));
      } else {
        await context.setLocale(Locale(_selectedLanguage!));
      }
    }
    
    // Mark onboarding as completed
    await prefs.setBool('onboarding_completed', true);
    
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const AuthWrapper()),
      );
    }
  }

  List<PageViewModel> _buildPages() {
    final pages = <PageViewModel>[
      // Notification Permission Page
      PageViewModel(
        title: 'notification_permission_title'.tr(),
        body: 'notification_permission_description'.tr(),
        image: Center(
          child: Image.asset(
            'assets/icons/notification.gif',
            width: 200,
            height: 200,
          ),
        ),
        decoration: _getPageDecoration(),
      ),
      
      // Location Permission Page
      PageViewModel(
        title: 'location_permission_title'.tr(),
        body: 'location_permission_description'.tr(),
        image: Center(
          child: Image.asset(
            'assets/icons/location.gif',
            width: 200,
            height: 200,
          ),
        ),
        decoration: _getPageDecoration(),
      ),
    ];

    // Battery Optimization Page (Android) or Background Refresh (iOS)
    if (Platform.isAndroid) {
      pages.add(
        PageViewModel(
          title: 'battery_optimization_title'.tr(),
          body: 'battery_optimization_description'.tr(),
          image: Center(
            child: Icon(
              Icons.battery_charging_full,
              size: 120,
              color: const Color(0xFF99CFCF),
            ),
          ),
          decoration: _getPageDecoration(),
        ),
      );
    } else if (Platform.isIOS) {
      pages.add(
        PageViewModel(
          title: 'background_refresh_title'.tr(),
          body: 'background_refresh_description'.tr(),
          image: Center(
            child: Icon(
              Icons.refresh,
              size: 120,
              color: const Color(0xFF99CFCF),
            ),
          ),
          decoration: _getPageDecoration(),
        ),
      );
    }

    // Language Selection Page
    pages.add(
      PageViewModel(
        title: 'select_language'.tr(),
        bodyWidget: Column(
          children: [
            const SizedBox(height: 20),
            Text(
              'select_language_description'.tr(),
              style: GoogleFonts.poppins(
                fontSize: 16,
                color: Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 30),
            _buildLanguageSelection(),
          ],
        ),
        image: Center(
          child: Image.asset(
            'assets/icons/language.gif',
            width: 200,
            height: 200,
          ),
        ),
        decoration: _getPageDecoration(),
      ),
    );

    return pages;
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    
    return Scaffold(
      extendBody: true,
      body: MediaQuery(
        data: mediaQuery.copyWith(
          padding: EdgeInsets.zero,
        ),
        child: IntroductionScreen(
          pages: _buildPages(),
        onDone: () {
          _saveLanguageAndComplete();
        },
        showSkipButton: false,
          skipOrBackFlex: 0,
          nextFlex: 0,
          showBackButton: true,
          back: Icon(
            Icons.arrow_back,
            color: const Color(0xFF99CFCF),
          ),
          skip: Text(
            'skip'.tr(),
            style: GoogleFonts.poppins(
              color: const Color(0xFF99CFCF),
              fontWeight: FontWeight.w600,
            ),
          ),
          next: Icon(
            Icons.arrow_forward,
            color: const Color(0xFF99CFCF),
          ),
          done: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF99CFCF),
              borderRadius: BorderRadius.circular(25),
            ),
            child: Text(
              'finish'.tr(),
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
          ),
          dotsDecorator: DotsDecorator(
            size: const Size.square(12.0),
            activeSize: const Size(24.0, 12.0),
            activeColor: const Color(0xFF99CFCF),
            color: Colors.grey[300]!,
            spacing: const EdgeInsets.symmetric(horizontal: 5.0),
            activeShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25.0),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25.0),
            ),
          ),
          dotsContainerDecorator: const ShapeDecoration(
            color: Colors.transparent,
            shape: RoundedRectangleBorder(),
          ),
          dotsFlex: 0,
          controlsPadding: const EdgeInsets.only(bottom: 50),
          safeAreaList: const [false, false, false, false], // [top, bottom, left, right] - Disable SafeArea on all sides
          isProgress: true,
          showNextButton: true,
          showDoneButton: true,
          onChange: (index) {
            // Request permissions when on that page
            final pages = _buildPages();
            if (index < pages.length) {
              if (index == 0) {
                _requestNotificationPermission();
              } else if (index == 1) {
                _requestLocationPermission();
              } else if (index == 2) {
                // Battery optimization page (Android) or Background refresh (iOS)
                _requestBatteryOptimization();
              }
            }
          },
        ),
      ),
    );
  }

  Widget _buildLanguageSelection() {
    final languages = [
      {'code': 'en', 'name': 'english'.tr(), 'locale': Locale('en')},
      {'code': 'tr', 'name': 'turkish'.tr(), 'locale': Locale('tr')},
      {'code': 'sr', 'name': 'serbian'.tr(), 'locale': Locale('sr')},
      {'code': 'sr_ME', 'name': 'montenegrin'.tr(), 'locale': Locale('sr', 'ME')},
    ];

    return Column(
      children: [
        const SizedBox(height: 20),
        ...languages.map((lang) {
          final isSelected = _selectedLanguage == lang['code'];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: InkWell(
              onTap: () async {
                setState(() {
                  _selectedLanguage = lang['code'] as String;
                });
                
                // Update locale immediately for better UX
                final locale = lang['locale'] as Locale;
                await context.setLocale(locale);
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isSelected 
                      ? const Color(0xFF99CFCF).withOpacity(0.2)
                      : Colors.grey[100],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected 
                        ? const Color(0xFF99CFCF)
                        : Colors.grey[300]!,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: isSelected 
                          ? const Color(0xFF99CFCF)
                          : Colors.grey[600],
                    ),
                    const SizedBox(width: 16),
                    Text(
                      lang['name'] as String,
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                        color: isSelected 
                            ? const Color(0xFF99CFCF)
                            : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ],
    );
  }

  PageDecoration _getPageDecoration() {
    return PageDecoration(
      titleTextStyle: GoogleFonts.poppins(
        fontSize: 28,
        fontWeight: FontWeight.bold,
        color: Colors.black87,
      ),
      bodyTextStyle: GoogleFonts.poppins(
        fontSize: 16,
        color: Colors.grey[600],
      ),
      bodyPadding: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 16.0),
      pageColor: Colors.white,
      imagePadding: const EdgeInsets.only(top: 80),
    );
  }

}

