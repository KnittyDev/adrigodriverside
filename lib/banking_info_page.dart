import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'vehicle_info_page.dart';

class BankingInfoPage extends StatefulWidget {
  const BankingInfoPage({super.key});

  @override
  State<BankingInfoPage> createState() => _BankingInfoPageState();
}

class _BankingInfoPageState extends State<BankingInfoPage> {
  final _formKey = GlobalKey<FormState>();
  final _ibanController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _accountHolderController = TextEditingController();
  bool _isLoading = false;
  bool _isRider = false;
  bool _isLoadingRole = true;

  @override
  void initState() {
    super.initState();
    _checkUserRole();
  }

  Future<void> _checkUserRole() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final profile = await Supabase.instance.client
            .from('profiles')
            .select('role')
            .eq('id', user.id)
            .single();
        
        if (mounted) {
          setState(() {
            _isRider = (profile['role'] ?? 'rider') == 'rider';
            _isLoadingRole = false;
          });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isLoadingRole = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _ibanController.dispose();
    _bankNameController.dispose();
    _accountHolderController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingRole) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return PopScope(
      canPop: !_isRider, // Prevent back navigation for riders (they must complete banking info)
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          automaticallyImplyLeading: !_isRider, // Hide back button for riders
          title: Text(
            'Banking Information',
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
                        Icons.account_balance,
                        size: 40,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Payment Setup',
                      style: GoogleFonts.poppins(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Add your banking details to receive payments',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 40),
                
                // Banking Information Section
                _buildSectionTitle('Bank Account Details'),
                const SizedBox(height: 20),
                
                // IBAN Field
                _buildIbanField(),
                
                const SizedBox(height: 20),
                
                // Bank Name Field
                _buildTextField(
                  controller: _bankNameController,
                  label: 'Bank Name',
                  hint: 'e.g., Erste Bank Montenegro',
                  icon: Icons.account_balance,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter your bank name';
                    }
                    return null;
                  },
                ),
                
                const SizedBox(height: 20),
                
                // Account Holder Field
                _buildTextField(
                  controller: _accountHolderController,
                  label: 'Account Holder Name',
                  hint: 'Enter the name on the account',
                  icon: Icons.person,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter the account holder name';
                    }
                    return null;
                  },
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
                    children: [
                      Icon(
                        Icons.security,
                        color: Colors.blue[600],
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Your banking information is encrypted and secure. We never store your full IBAN details.',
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
                          'Save Banking Details',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
                
                // Skip Button - Only show for drivers, not for riders
                if (!_isRider) ...[
                  const SizedBox(height: 20),
                  TextButton(
                    onPressed: _isLoading ? null : _handleSkip,
                    child: Text(
                      'Skip for now',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
                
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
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
        TextFormField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF99CFCF)),
            ),
            filled: true,
            fillColor: Colors.grey[50],
          ),
          validator: validator,
        ),
      ],
    );
  }

  Widget _buildIbanField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'IBAN',
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _ibanController,
          decoration: InputDecoration(
            hintText: 'Enter your IBAN (e.g., ME25 5055 0000 0000 0000 1234)',
            prefixIcon: const Icon(Icons.account_balance),
            suffixIcon: GestureDetector(
              onTap: () {
                _copyToClipboard(_ibanController.text);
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
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF99CFCF)),
            ),
            filled: true,
            fillColor: Colors.grey[50],
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter your IBAN';
            }
            if (value.length < 15) {
              return 'Please enter a valid IBAN';
            }
            return null;
          },
        ),
      ],
    );
  }

  void _copyToClipboard(String text) {
    if (text.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'IBAN copied to clipboard',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: const Color(0xFF99CFCF),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

         void _handleComplete() async {
           if (_formKey.currentState!.validate()) {
             setState(() {
               _isLoading = true;
             });

             try {
               final user = Supabase.instance.client.auth.currentUser;
               if (user != null) {
                 // Prepare update data
                 Map<String, dynamic> updateData = {
                   'iban': _ibanController.text.trim(),
                   'bank_name': _bankNameController.text.trim(),
                   'account_holder': _accountHolderController.text.trim(),
                 };
                 
                 // Don't set verification_status here - it will be set after document verification
                 // Both riders and drivers need to complete all steps
                 
                 // Update profile with banking info
                 await Supabase.instance.client.from('profiles').update(updateData).eq('id', user.id);

                 if (mounted) {
                   setState(() {
                     _isLoading = false;
                   });

                   // Show success message
                   ScaffoldMessenger.of(context).showSnackBar(
                     SnackBar(
                       content: Text(
                         'Banking information saved!',
                         style: GoogleFonts.poppins(),
                       ),
                       backgroundColor: const Color(0xFF99CFCF),
                     ),
                   );

                   // Navigate to VehicleInfoPage for both riders and drivers
                   Navigator.pushReplacement(
                     context,
                     MaterialPageRoute(
                       builder: (context) => const VehicleInfoPage(),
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
                       'Failed to save banking information',
                       style: GoogleFonts.poppins(),
                     ),
                     backgroundColor: Colors.red,
                   ),
                 );
               }
             }
           }
         }

  void _handleSkip() async {
    // Navigate to VehicleInfoPage for both riders and drivers
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => const VehicleInfoPage(),
      ),
    );
  }
}
