import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'dart:io';
import 'verification_pending_page.dart';

class DocumentVerificationPage extends StatefulWidget {
  const DocumentVerificationPage({super.key});

  @override
  State<DocumentVerificationPage> createState() => _DocumentVerificationPageState();
}

class _DocumentVerificationPageState extends State<DocumentVerificationPage> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  
  // Image variables
  File? _idCardImage;
  File? _driverLicenseImage;
  final ImagePicker _picker = ImagePicker();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // Prevent back navigation (driver must complete document verification)
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          automaticallyImplyLeading: false, // Hide back button
          title: Text(
            'document_verification'.tr(),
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
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFF99CFCF),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.verified_user,
                        size: 40,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'verify_identity'.tr(),
                      style: GoogleFonts.poppins(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'upload_documents_description'.tr(),
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
                
                const SizedBox(height: 40),
                
                // ID Card Section
                _buildSectionTitle('id_card'.tr()),
                const SizedBox(height: 16),
                _buildImagePicker(
                  image: _idCardImage,
                  label: 'id_card_photo'.tr(),
                  hint: 'tap_to_upload_id_card'.tr(),
                  icon: Icons.credit_card,
                  onTap: () => _showImageSourceDialog(isIdCard: true),
                  onRemove: () => _removeImage(isIdCard: true),
                ),
                if (_idCardImage == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'id_card_required'.tr(),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.red[600],
                      ),
                    ),
                  ),
                
                const SizedBox(height: 32),
                
                // Driver License Section
                _buildSectionTitle('driver_license'.tr()),
                const SizedBox(height: 16),
                _buildImagePicker(
                  image: _driverLicenseImage,
                  label: 'driver_license_photo'.tr(),
                  hint: 'tap_to_upload_driver_license'.tr(),
                  icon: Icons.badge,
                  onTap: () => _showImageSourceDialog(isIdCard: false),
                  onRemove: () => _removeImage(isIdCard: false),
                ),
                if (_driverLicenseImage == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'driver_license_required'.tr(),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.red[600],
                      ),
                    ),
                  ),
                
                const SizedBox(height: 40),
                
                // Security Notice
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue[50],
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue[200]!),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.security,
                        color: Colors.blue[600],
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'documents_security_notice'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.blue[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 40),
                
                // Complete Button
                ElevatedButton(
                  onPressed: _isLoading ? null : _handleComplete,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF99CFCF),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'complete_registration'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
                
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.black87,
      ),
    );
  }

  Widget _buildImagePicker({
    required File? image,
    required String label,
    required String hint,
    required IconData icon,
    required VoidCallback onTap,
    required VoidCallback onRemove,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: onTap,
          child: Container(
            height: 200,
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: image != null ? const Color(0xFF99CFCF) : Colors.grey[300]!,
                width: 2,
              ),
            ),
            child: image != null
                ? Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(
                          image,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: GestureDetector(
                          onTap: onRemove,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 48,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        hint,
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: Colors.grey[600],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'or_take_photo'.tr(),
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  void _showImageSourceDialog({required bool isIdCard}) {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: Text(
                  'take_photo'.tr(),
                  style: GoogleFonts.poppins(),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.camera, isIdCard: isIdCard);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: Text(
                  'choose_from_gallery'.tr(),
                  style: GoogleFonts.poppins(),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.gallery, isIdCard: isIdCard);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickImage(ImageSource source, {required bool isIdCard}) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      
      if (image != null) {
        setState(() {
          if (isIdCard) {
            _idCardImage = File(image.path);
          } else {
            _driverLicenseImage = File(image.path);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'failed_to_pick_image'.tr(),
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _removeImage({required bool isIdCard}) {
    setState(() {
      if (isIdCard) {
        _idCardImage = null;
      } else {
        _driverLicenseImage = null;
      }
    });
  }

  Future<void> _handleComplete() async {
    // Validate that both images are selected
    if (_idCardImage == null || _driverLicenseImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'please_upload_both_documents'.tr(),
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        // Upload ID Card
        final idCardFileName = '${user.id}_id_card_${DateTime.now().millisecondsSinceEpoch}.jpg';
        
        await Supabase.instance.client.storage
            .from('driver-documents')
            .upload(idCardFileName, _idCardImage!);
        
        final idCardUrl = Supabase.instance.client.storage
            .from('driver-documents')
            .getPublicUrl(idCardFileName);

        // Upload Driver License
        final licenseFileName = '${user.id}_driver_license_${DateTime.now().millisecondsSinceEpoch}.jpg';
        
        await Supabase.instance.client.storage
            .from('driver-documents')
            .upload(licenseFileName, _driverLicenseImage!);
        
        final licenseUrl = Supabase.instance.client.storage
            .from('driver-documents')
            .getPublicUrl(licenseFileName);

        // Update profile with document URLs and set verification status
        // Both riders and drivers complete the same process and become drivers
        await Supabase.instance.client.from('profiles').update({
          'id_card_url': idCardUrl,
          'driver_license_url': licenseUrl,
          'role': 'driver', // Both riders and drivers become drivers after completing all steps
          'driver_status': 'offline',
          'verified': true,
          'verification_status': 'under_review', // Set verification status for review
          'verification_submitted_at': DateTime.now().toIso8601String(),
        }).eq('id', user.id);

        // Check if wallet exists, if not create one with 0 balance
        final existingWallet = await Supabase.instance.client
            .from('user_wallets')
            .select('id')
            .eq('user_id', user.id)
            .maybeSingle();

        if (existingWallet == null) {
          // Create wallet with 0 balance
          await Supabase.instance.client.from('user_wallets').insert({
            'user_id': user.id,
            'balance': 0.00,
          });
        }

        if (mounted) {
          setState(() {
            _isLoading = false;
          });

          // Show success message
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'documents_uploaded_successfully'.tr(),
                style: GoogleFonts.poppins(),
              ),
              backgroundColor: const Color(0xFF99CFCF),
            ),
          );

          // Navigate to verification pending page
          // User will stay here until verification_status is approved
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => const VerificationPendingPage(),
            ),
          );
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'failed_to_upload_documents'.tr(),
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

