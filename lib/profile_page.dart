import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_page.dart';
import 'edit_profile_page.dart';
import 'driver_reviews_page.dart';
import 'missions_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  // Real driver data from Supabase
  Map<String, dynamic> driverData = {
    'name': 'Loading...',
    'email': 'Loading...',
    'phone': 'Loading...',
    'rating': 4.8,
    'totalRides': 1247,
    'totalEarnings': '€2,847.50',
    'joinDate': DateTime.now().toIso8601String(),
    'vehicle': 'Loading...',
    'licensePlate': 'Loading...',
    'vehicleColor': 'Loading...',
    'status': 'Online',
    'iban': 'Loading...',
    'bankName': 'Loading...',
    'accountHolder': 'Loading...',
    'verification_status': 'pending',
    'verification_submitted_at': null,
  };
  
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDriverData();
  }

  Future<void> _loadDriverData() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        // Load profile data
        final profile = await Supabase.instance.client
            .from('profiles')
            .select('*')
            .eq('id', user.id)
            .single();

        // Load statistics data
        final statistics = await _loadStatistics(user.id);

        if (mounted) {
          setState(() {
            driverData = {
              ...driverData,
              'name': profile['full_name'] ?? 'Unknown',
              'email': user.email ?? 'Unknown',
              'phone': profile['phone_number'] ?? 'Unknown',
              'joinDate': profile['created_at'] ?? DateTime.now().toIso8601String(),
              'vehicle': profile['vehicle_make'] ?? 'Not provided',
              'licensePlate': profile['vehicle_plate'] ?? 'Not provided',
              'vehicleColor': profile['vehicle_color'] ?? 'Not provided',
              'iban': profile['iban'] ?? 'Not provided',
              'bankName': profile['bank_name'] ?? 'Not provided',
              'accountHolder': profile['account_holder'] ?? 'Not provided',
              'avatar_url': profile['avatar_url'],
              'verification_status': profile['verification_status'] ?? 'pending',
              'verification_submitted_at': profile['verification_submitted_at'],
              // Statistics data
              'rating': statistics['rating'] ?? 0.0,
              'totalRides': statistics['total_rides'] ?? 0,
              'totalEarnings': statistics['total_earnings'] ?? '€0.00',
              'status': _getDriverStatus(profile['driver_status']),
            };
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

  Future<Map<String, dynamic>> _loadStatistics(String userId) async {
    try {
      // Load total rides from ride_requests table
      final ridesResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('id')
          .eq('driver_id', userId)
          .eq('status', 'completed');

      final totalRides = ridesResponse.length;

      // Load total earnings from wallet transactions
      final earningsResponse = await Supabase.instance.client
          .from('wallet_transactions')
          .select('amount')
          .eq('user_id', userId)
          .eq('transaction_type', 'ride_earning');

      final totalEarnings = earningsResponse.fold<double>(0.0, (sum, transaction) => 
        sum + (double.tryParse(transaction['amount'].toString()) ?? 0.0));

      // Load current rating (from profiles table)
      final profileResponse = await Supabase.instance.client
          .from('profiles')
          .select('rating')
          .eq('id', userId)
          .single();

      debugPrint('Statistics loaded - Rides: $totalRides, Earnings: $totalEarnings, Rating: ${profileResponse['rating']}');

      return {
        'total_rides': totalRides,
        'total_earnings': '€${totalEarnings.toStringAsFixed(2)}',
        'rating': profileResponse['rating'] ?? 0.0,
      };
    } catch (e) {
      debugPrint('Error loading statistics: $e');
      return {
        'total_rides': 0,
        'total_earnings': '€0.00',
        'rating': 0.0,
      };
    }
  }

  String _getDriverStatus(String? status) {
    switch (status) {
      case 'available':
        return 'available'.tr();
      case 'busy':
        return 'busy'.tr();
      case 'offline':
        return 'offline'.tr();
      default:
        return 'Unknown';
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
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'profile'.tr(),
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // Verification Status Card
              _buildVerificationStatusCard(),
              const SizedBox(height: 20),
              
            // Profile Header
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Profile Photo
                  _buildProfileAvatar(),
                  const SizedBox(height: 16),
                  
                  // Driver Name
                  Text(
                    driverData['name'] ?? 'Unknown Driver',
                    style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  
                  // Rating
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.star,
                        color: Colors.amber[600],
                        size: 20,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${driverData['rating']}',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '(${driverData['totalRides']} ${'rides_suffix'.tr()})',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 16),
                  
                  // Status Badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green[50],
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.green[300]!),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          driverData['status'] ?? 'Unknown',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.green[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Driver Information
            _buildInfoSection('personal_information'.tr(), [
              _buildInfoItem('email'.tr(), driverData['email'] ?? 'Unknown'),
              _buildInfoItem('phone'.tr(), driverData['phone'] ?? 'Unknown'),
              _buildInfoItem('member_since'.tr(), _formatDate(driverData['joinDate'])),
            ]),
            
            const SizedBox(height: 20),
            
            // Vehicle Information
            _buildInfoSection('vehicle_information'.tr(), [
              _buildInfoItem('vehicle'.tr(), driverData['vehicle'] ?? 'Unknown'),
              _buildInfoItem('license_plate'.tr(), driverData['licensePlate'] ?? 'Unknown'),
              _buildInfoItem('color'.tr(), driverData['vehicleColor'] ?? 'Unknown'),
            ]),
            
            const SizedBox(height: 20),
            
            // Statistics
            _buildInfoSection('statistics'.tr(), [
              _buildInfoItem('total_rides'.tr(), '${driverData['totalRides']}'),
              _buildInfoItem('total_earnings'.tr(), driverData['totalEarnings'] ?? '€0.00'),
            ]),
            
            const SizedBox(height: 20),
            
            // Banking Information
            _buildInfoSection('banking_information'.tr(), [
              _buildIbanItem('iban'.tr(), driverData['iban'] ?? 'Not provided'),
              _buildInfoItem('bank_name'.tr(), driverData['bankName'] ?? 'Not provided'),
              _buildInfoItem('account_holder'.tr(), driverData['accountHolder'] ?? 'Not provided'),
            ]),
            
            const SizedBox(height: 20),
            
            // Language Settings
            _buildLanguageSection(),
            
            const SizedBox(height: 24),
            
            // Your Reviews Button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const DriverReviewsPage(),
                    ),
                  );
                },
                icon: const Icon(Icons.star, color: Color(0xFF99CFCF)),
                label: Text(
                  'your_reviews'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF99CFCF),
                  side: const BorderSide(color: Color(0xFF99CFCF)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const EditProfilePage(),
                        ),
                      );
                      // Refresh data when returning from edit page
                      _loadDriverData();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF99CFCF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'edit_profile'.tr(),
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const MissionsPage(),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF99CFCF),
                      side: const BorderSide(color: Color(0xFF99CFCF)),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.assignment,
                          size: 20,
                          color: Color(0xFF99CFCF),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'missions'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Logout Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _handleLogout,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red[600],
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'logout'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            
            // Bottom padding to ensure buttons are not cut off
            const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoSection(String title, List<Widget> items) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          ...items,
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: Colors.black87,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIbanItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      color: Colors.black87,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (value != 'Not provided')
                  GestureDetector(
                    onTap: () {
                      _copyToClipboard(value);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF99CFCF).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Icon(
                        Icons.copy,
                        size: 16,
                        color: const Color(0xFF99CFCF),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _copyToClipboard(String text) {
    // In a real app, you would use Clipboard.setData()
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'iban_copied'.tr(),
          style: GoogleFonts.poppins(),
        ),
        backgroundColor: const Color(0xFF99CFCF),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _handleLogout() async {
    try {
      await Supabase.instance.client.auth.signOut();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
          (route) => false,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'failed_to_logout'.tr(),
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _formatDate(String? dateString) {
    if (dateString == null) return 'Unknown';
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return 'Unknown';
    }
  }

  Widget _buildProfileAvatar() {
    final avatarUrl = driverData['avatar_url'];
    
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF99CFCF),
        border: Border.all(
          color: const Color(0xFF99CFCF),
          width: 3,
        ),
      ),
      child: ClipOval(
        child: avatarUrl != null && avatarUrl.isNotEmpty
            ? Image.network(
                avatarUrl,
                width: 100,
                height: 100,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return const Icon(
                    Icons.person,
                    size: 50,
                    color: Colors.white,
                  );
                },
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white,
                    ),
                  );
                },
              )
            : const Icon(
                Icons.person,
                size: 50,
                color: Colors.white,
              ),
      ),
    );
  }

  Widget _buildVerificationStatusCard() {
    final status = driverData['verification_status'] ?? 'pending';
    final submittedAt = driverData['verification_submitted_at'];
    
    Color statusColor;
    IconData statusIcon;
    String statusText;
    String statusDescription;

    switch (status) {
      case 'pending':
        statusColor = Colors.orange;
        statusIcon = Icons.pending;
        statusText = 'verification_pending'.tr();
        statusDescription = 'verification_pending_desc'.tr();
        break;
      case 'under_review':
        statusColor = Colors.blue;
        statusIcon = Icons.visibility;
        statusText = 'verification_under_review'.tr();
        statusDescription = 'verification_under_review_desc'.tr();
        break;
      case 'approved':
        statusColor = Colors.green;
        statusIcon = Icons.check_circle;
        statusText = 'verification_approved'.tr();
        statusDescription = 'verification_approved_desc'.tr();
        break;
      case 'rejected':
        statusColor = Colors.red;
        statusIcon = Icons.cancel;
        statusText = 'verification_rejected'.tr();
        statusDescription = 'verification_rejected_desc'.tr();
        break;
      default:
        statusColor = Colors.grey;
        statusIcon = Icons.help;
        statusText = 'unknown_status'.tr();
        statusDescription = 'contact_support'.tr();
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  statusIcon,
                  color: statusColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusText,
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                    Text(
                      statusDescription,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (submittedAt != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${'submitted'.tr()}: ${_formatDate(submittedAt)}',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLanguageSection() {
    final currentLocale = context.locale;
    String currentLanguageName = '';
    
    if (currentLocale.languageCode == 'tr') {
      currentLanguageName = 'turkish'.tr();
    } else if (currentLocale.languageCode == 'sr' && currentLocale.countryCode == 'ME') {
      currentLanguageName = 'montenegrin'.tr();
    } else if (currentLocale.languageCode == 'sr') {
      currentLanguageName = 'serbian'.tr();
    } else {
      currentLanguageName = 'english'.tr();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'language'.tr(),
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.language,
                    color: const Color(0xFF99CFCF),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    currentLanguageName,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: () => _showLanguageDialog(),
                child: Text(
                  'select_language'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF99CFCF),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showLanguageDialog() async {
    final currentLocale = context.locale;
    
    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'select_language'.tr(),
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildLanguageOption(
                context,
                Locale('en'),
                'english'.tr(),
                currentLocale.languageCode == 'en',
                Icons.language,
              ),
              const SizedBox(height: 8),
              _buildLanguageOption(
                context,
                Locale('tr'),
                'turkish'.tr(),
                currentLocale.languageCode == 'tr',
                Icons.language,
              ),
              const SizedBox(height: 8),
              _buildLanguageOption(
                context,
                Locale('sr'),
                'serbian'.tr(),
                currentLocale.languageCode == 'sr' && currentLocale.countryCode != 'ME',
                Icons.language,
              ),
              const SizedBox(height: 8),
              _buildLanguageOption(
                context,
                Locale('sr', 'ME'),
                'montenegrin'.tr(),
                currentLocale.languageCode == 'sr' && currentLocale.countryCode == 'ME',
                Icons.language,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLanguageOption(
    BuildContext context,
    Locale locale,
    String languageName,
    bool isSelected,
    IconData icon,
  ) {
    return ListTile(
      leading: Icon(
        icon,
        color: isSelected ? const Color(0xFF99CFCF) : Colors.grey,
      ),
      title: Text(
        languageName,
        style: GoogleFonts.poppins(
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
          color: isSelected ? const Color(0xFF99CFCF) : Colors.black87,
        ),
      ),
      trailing: isSelected
          ? Icon(
              Icons.check_circle,
              color: const Color(0xFF99CFCF),
            )
          : null,
      onTap: () async {
        Navigator.pop(context);
        await _changeLanguage(locale);
      },
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isSelected ? const Color(0xFF99CFCF) : Colors.transparent,
          width: 2,
        ),
      ),
    );
  }

  Future<void> _changeLanguage(Locale locale) async {
    try {
      // Save language preference
      final prefs = await SharedPreferences.getInstance();
      final localeString = locale.countryCode != null
          ? '${locale.languageCode}_${locale.countryCode}'
          : locale.languageCode;
      await prefs.setString('selected_locale', localeString);

      // Change app language
      if (mounted) {
        await context.setLocale(locale);
      }
    } catch (e) {
      debugPrint('Error changing language: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error changing language: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
