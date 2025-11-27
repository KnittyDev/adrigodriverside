import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:easy_localization/easy_localization.dart';

class WithdrawHistoryPage extends StatefulWidget {
  const WithdrawHistoryPage({super.key});

  @override
  State<WithdrawHistoryPage> createState() => _WithdrawHistoryPageState();
}

class _WithdrawHistoryPageState extends State<WithdrawHistoryPage> {
  String _selectedFilter = 'all';
  final List<String> _filterOptions = ['all', 'pending', 'approved', 'completed', 'rejected', 'cancelled'];
  
  List<Map<String, dynamic>> _withdrawHistory = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadWithdrawHistory();
  }

  Future<void> _loadWithdrawHistory() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final response = await Supabase.instance.client
            .from('withdraw_requests')
            .select('*')
            .eq('driver_id', user.id)
            .order('created_at', ascending: false);

        setState(() {
          _withdrawHistory = response.map((request) => {
            'id': request['id'],
            'amount': request['amount'],
            'status': _mapStatus(request['status']),
            'requestedAt': request['created_at'],
            'processedAt': request['processed_at'],
            'method': _mapPaymentMethod(request['payment_method']),
            'bankDetails': request['bank_account_details'],
            'adminNotes': request['admin_notes'],
            'processedBy': request['processed_by'],
          }).toList();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_loading_withdraw_history'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _mapStatus(String status) {
    switch (status) {
      case 'pending':
        return 'pending';
      case 'approved':
        return 'approved';
      case 'completed':
        return 'completed';
      case 'rejected':
        return 'rejected';
      case 'cancelled':
        return 'cancelled';
      default:
        return status;
    }
  }
  
  String _getStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'pending'.tr();
      case 'approved':
        return 'approved'.tr();
      case 'completed':
        return 'completed'.tr();
      case 'rejected':
        return 'rejected'.tr();
      case 'cancelled':
        return 'cancelled'.tr();
      default:
        return status;
    }
  }

  String _mapPaymentMethod(String method) {
    switch (method) {
      case 'bank_transfer':
        return 'bank_transfer'.tr();
      case 'paypal':
        return 'paypal'.tr();
      case 'crypto':
        return 'cryptocurrency'.tr();
      default:
        return method;
    }
  }
  
  String _getFilterLabel(String filter) {
    switch (filter.toLowerCase()) {
      case 'all':
        return 'all'.tr();
      case 'pending':
        return 'pending'.tr();
      case 'approved':
        return 'approved'.tr();
      case 'completed':
        return 'completed'.tr();
      case 'rejected':
        return 'rejected'.tr();
      case 'cancelled':
        return 'cancelled'.tr();
      default:
        return filter;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredHistory = _getFilteredHistory();

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(
          'withdraw_history'.tr(),
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF99CFCF),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadWithdrawHistory,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF99CFCF)),
              ),
            )
          : Column(
              children: [
                // Filter Section
                Container(
                  padding: const EdgeInsets.all(20),
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'filter_by_status'.tr(),
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _filterOptions.map((filter) {
                            final isSelected = _selectedFilter == filter;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(
                                  _getFilterLabel(filter),
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: isSelected ? Colors.white : Colors.black87,
                                  ),
                                ),
                                selected: isSelected,
                                onSelected: (selected) {
                                  setState(() {
                                    _selectedFilter = filter;
                                  });
                                },
                                backgroundColor: Colors.grey[100],
                                selectedColor: const Color(0xFF99CFCF),
                                checkmarkColor: Colors.white,
                                side: BorderSide(
                                  color: isSelected ? const Color(0xFF99CFCF) : Colors.grey[300]!,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                
                // History List
                Expanded(
                  child: filteredHistory.isEmpty
                      ? _buildEmptyState()
                      : ListView.builder(
                          padding: const EdgeInsets.all(20),
                          itemCount: filteredHistory.length,
                          itemBuilder: (context, index) {
                            final withdraw = filteredHistory[index];
                            return _buildWithdrawCard(withdraw);
                          },
                        ),
                ),
              ],
            ),
    );
  }

  List<Map<String, dynamic>> _getFilteredHistory() {
    if (_selectedFilter == 'all') {
      return _withdrawHistory;
    }
    return _withdrawHistory.where((withdraw) {
      return withdraw['status'].toLowerCase() == _selectedFilter.toLowerCase();
    }).toList();
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(60),
            ),
            child: Icon(
              Icons.history,
              size: 60,
              color: Colors.grey[400],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'no_withdraw_history'.tr(),
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'no_withdrawals_yet'.tr(),
            style: GoogleFonts.poppins(
              fontSize: 16,
              color: Colors.grey[600],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildWithdrawCard(Map<String, dynamic> withdraw) {
    final status = withdraw['status'];
    final statusLabel = _getStatusLabel(status);
    final statusColor = _getStatusColor(status);
    final statusIcon = _getStatusIcon(status);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with ID and Status
          Row(
            children: [
              Expanded(
                child: Text(
                  '${'withdraw_history'.tr()} #${withdraw['id']}',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        statusIcon,
                        size: 14,
                        color: statusColor,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          statusLabel,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: statusColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Amount
          Row(
            children: [
              Text(
                'amount_label'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '€${withdraw['amount'].toStringAsFixed(2)}',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          
          // Method and Bank Details
          _buildInfoRow('method_label'.tr(), withdraw['method']),
          if (withdraw['bankDetails'] != null) ...[
            if (withdraw['bankDetails']['bank_name'] != null)
              _buildInfoRow('bank_label'.tr(), withdraw['bankDetails']['bank_name']),
            if (withdraw['bankDetails']['account_holder'] != null)
              _buildInfoRow('account_holder_label'.tr(), withdraw['bankDetails']['account_holder']),
            if (withdraw['bankDetails']['iban'] != null)
              _buildInfoRow('iban_label'.tr(), _maskIban(withdraw['bankDetails']['iban'])),
            if (withdraw['bankDetails']['swift'] != null)
              _buildInfoRow('swift_label'.tr(), withdraw['bankDetails']['swift']),
          ],
          
          // Admin Notes (if available)
          if (withdraw['adminNotes'] != null)
            _buildInfoRow('admin_notes_label'.tr(), withdraw['adminNotes']),
          
          const SizedBox(height: 16),
          
          // Dates
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'requested'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey[500],
                          ),
                        ),
                        Text(
                          _formatDate(withdraw['requestedAt']),
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Colors.black87,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (withdraw['processedAt'] != null) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'processed'.tr(),
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: Colors.grey[500],
                            ),
                          ),
                          Text(
                            _formatDate(withdraw['processedAt']),
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.black87,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {bool isError = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: isError ? Colors.red : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Colors.green;
      case 'approved':
        return Colors.blue;
      case 'pending':
        return Colors.orange;
      case 'rejected':
        return Colors.red;
      case 'cancelled':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Icons.check_circle;
      case 'approved':
        return Icons.thumb_up;
      case 'pending':
        return Icons.schedule;
      case 'rejected':
        return Icons.cancel;
      case 'cancelled':
        return Icons.block;
      default:
        return Icons.help;
    }
  }


  String _maskIban(String iban) {
    if (iban.length <= 8) return iban;
    final start = iban.substring(0, 4);
    final end = iban.substring(iban.length - 4);
    final middle = '*' * (iban.length - 8);
    return '$start$middle$end';
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year} at ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
    } catch (e) {
      return 'unknown_date'.tr();
    }
  }
}
