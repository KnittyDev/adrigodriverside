import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'withdraw_history_page.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  String selectedPeriod = 'This Week';
  bool isLoading = false;
  bool isBalanceVisible = true; // Add balance visibility toggle
  
  // Real wallet data from Supabase
  Map<String, dynamic> walletData = {
    'balance': 0.0,
    'thisWeekEarnings': 0.0,
    'lastWeekEarnings': 0.0,
    'totalEarnings': 0.0,
    'pendingWithdrawal': 0.0,
  };
  
  List<Map<String, dynamic>> transactions = [];

  @override
  void initState() {
    super.initState();
    _loadWalletData();
  }

  Future<void> _loadWalletData() async {
    setState(() {
      isLoading = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        // Load wallet balance
        final walletResponse = await Supabase.instance.client
            .from('user_wallets')
            .select('balance')
            .eq('user_id', user.id)
            .single();
        
        // Load transactions
        final transactionsResponse = await Supabase.instance.client
            .from('wallet_transactions')
            .select('*')
            .eq('user_id', user.id)
            .order('created_at', ascending: false)
            .limit(10);
        
        // Calculate earnings
        final thisWeekEarnings = await _calculateWeeklyEarnings(0);
        final lastWeekEarnings = await _calculateWeeklyEarnings(1);
        final totalEarnings = await _calculateTotalEarnings();
        final pendingWithdrawal = await _calculatePendingWithdrawals();
        
        if (mounted) {
          setState(() {
            walletData = {
              'balance': walletResponse['balance'] ?? 0.0,
              'thisWeekEarnings': thisWeekEarnings,
              'lastWeekEarnings': lastWeekEarnings,
              'totalEarnings': totalEarnings,
              'pendingWithdrawal': pendingWithdrawal,
            };
            transactions = transactionsResponse.map((transaction) => {
              'id': transaction['id'],
              'date': _formatDate(transaction['created_at']),
              'time': _formatTime(transaction['created_at']),
              'created_at': transaction['created_at'], // Keep original for filtering
              'type': _getTransactionType(transaction['transaction_type']),
              'amount': _formatAmount(transaction['amount']),
              'description': transaction['description'] ?? '',
              'status': 'completed'.tr(),
              'icon': _getTransactionIcon(transaction['transaction_type']),
              'color': _getTransactionColor(transaction['transaction_type']),
            }).toList();
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error_loading_wallet_data'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<double> _calculateWeeklyEarnings(int weekOffset) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return 0.0;
      
      final startDate = DateTime.now().subtract(Duration(days: (weekOffset + 1) * 7));
      final endDate = DateTime.now().subtract(Duration(days: weekOffset * 7));
      
      final response = await Supabase.instance.client
          .from('wallet_transactions')
          .select('amount')
          .eq('user_id', user.id)
          .eq('transaction_type', 'ride_earnings')
          .gte('created_at', startDate.toIso8601String())
          .lt('created_at', endDate.toIso8601String());
      
      return response.fold<double>(0.0, (sum, transaction) => 
        sum + (double.tryParse(transaction['amount'].toString()) ?? 0.0));
    } catch (e) {
      return 0.0;
    }
  }

  Future<double> _calculateTotalEarnings() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return 0.0;
      
      final response = await Supabase.instance.client
          .from('wallet_transactions')
          .select('amount')
          .eq('user_id', user.id)
          .eq('transaction_type', 'ride_earnings');
      
      return response.fold<double>(0.0, (sum, transaction) => 
        sum + (double.tryParse(transaction['amount'].toString()) ?? 0.0));
    } catch (e) {
      return 0.0;
    }
  }

  Future<double> _calculatePendingWithdrawals() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return 0.0;
      
      // Check if there are any pending withdrawal requests
      final response = await Supabase.instance.client
          .from('withdraw_requests')
          .select('amount')
          .eq('driver_id', user.id)
          .or('status.eq.pending,status.eq.approved');
      
      return response.fold<double>(0.0, (sum, request) => 
        sum + (double.tryParse(request['amount'].toString()) ?? 0.0));
    } catch (e) {
      return 0.0;
    }
  }

  String _formatDate(String dateTime) {
    final date = DateTime.parse(dateTime);
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String _formatTime(String dateTime) {
    final date = DateTime.parse(dateTime);
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  String _formatAmount(dynamic amount) {
    final value = double.tryParse(amount.toString()) ?? 0.0;
    return value >= 0 ? '+€${value.toStringAsFixed(2)}' : '-€${(-value).toStringAsFixed(2)}';
  }

  String _getTransactionType(String type) {
    switch (type) {
      case 'ride_earning':
        return 'earning'.tr();
      case 'ride_earnings':
        return 'earning'.tr();
      case 'commission':
        return 'commission'.tr();
      case 'withdrawal':
        return 'withdrawal'.tr();
      default:
        return 'transaction'.tr();
    }
  }

  IconData _getTransactionIcon(String type) {
    switch (type) {
      case 'ride_earning':
        return Icons.directions_car;
      case 'ride_earnings':
        return Icons.directions_car;
      case 'commission':
        return Icons.remove_circle;
      case 'withdrawal':
        return Icons.account_balance_wallet;
      default:
        return Icons.money;
    }
  }

  Color _getTransactionColor(String type) {
    switch (type) {
      case 'ride_earning':
        return Colors.green;
      case 'ride_earnings':
        return Colors.green;
      case 'commission':
        return Colors.orange;
      case 'withdrawal':
        return Colors.red;
      default:
        return Colors.blue;
    }
  }


  List<Map<String, dynamic>> get filteredTransactions {
    if (selectedPeriod == 'This Week') {
      return transactions.where((transaction) {
        final date = DateTime.parse(transaction['created_at']);
        final now = DateTime.now();
        final weekAgo = now.subtract(const Duration(days: 7));
        return date.isAfter(weekAgo);
      }).toList();
    } else if (selectedPeriod == 'Last Week') {
      return transactions.where((transaction) {
        final date = DateTime.parse(transaction['created_at']);
        final now = DateTime.now();
        final twoWeeksAgo = now.subtract(const Duration(days: 14));
        final weekAgo = now.subtract(const Duration(days: 7));
        return date.isAfter(twoWeeksAgo) && date.isBefore(weekAgo);
      }).toList();
    }
    return transactions;
  }

  String _getPeriodLabel(String period) {
    switch (period) {
      case 'This Week':
        return 'this_week'.tr();
      case 'Last Week':
        return 'last_week'.tr();
      case 'All Time':
        return 'all_time'.tr();
      default:
        return period;
    }
  }

  String _translateDescription(String description) {
    if (description.isEmpty) {
      return 'unknown'.tr();
    }
    
    // Handle "Ride completed - cash payment" format
    if (description.toLowerCase().startsWith('ride completed -')) {
      final parts = description.split(' - ');
      if (parts.length >= 2) {
        final paymentMethod = parts[1].replaceAll(' payment', '').trim();
        String translatedPayment = paymentMethod;
        
        if (paymentMethod.toLowerCase() == 'cash') {
          translatedPayment = 'cash_payment'.tr();
        } else if (paymentMethod.toLowerCase().contains('online')) {
          translatedPayment = 'online_payment_lower'.tr();
        }
        
        return 'ride_completed_payment'.tr().replaceAll('{payment}', translatedPayment);
      }
    }
    
    // Handle "Commission fee - cash payment (13.5%)" format
    if (description.toLowerCase().startsWith('commission fee -')) {
      final regex = RegExp(r'Commission fee - (.+?) payment \(([\d.]+)%\)', caseSensitive: false);
      final match = regex.firstMatch(description);
      
      if (match != null) {
        final paymentMethod = match.group(1)!.trim();
        final percentage = match.group(2)!;
        
        String translatedPayment = paymentMethod;
        if (paymentMethod.toLowerCase() == 'cash') {
          translatedPayment = 'cash_payment'.tr();
        } else if (paymentMethod.toLowerCase().contains('online')) {
          translatedPayment = 'online_payment_lower'.tr();
        }
        
        return 'commission_fee_payment'.tr()
            .replaceAll('{payment}', translatedPayment)
            .replaceAll('{percentage}', percentage);
      }
      
      // Fallback: simple commission fee translation
      if (description.toLowerCase().contains('commission fee')) {
        return description.replaceAll(
          RegExp(r'Commission fee', caseSensitive: false),
          'commission_fee'.tr()
        );
      }
    }
    
    // Return original if no pattern matches
    return description;
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: Text(
            'wallet'.tr(),
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          centerTitle: true,
        ),
        body: const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF99CFCF)),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Wallet',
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
              // Balance Card
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF99CFCF), Color(0xFF7BB3B3)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF99CFCF).withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'available_balance'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            color: Colors.white.withValues(alpha: 0.9),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  isBalanceVisible = !isBalanceVisible;
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  isBalanceVisible ? Icons.visibility : Icons.visibility_off,
                                  color: Colors.white.withValues(alpha: 0.9),
                                  size: 20,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.account_balance_wallet,
                              color: Colors.white.withValues(alpha: 0.9),
                              size: 24,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isBalanceVisible 
                        ? '€${(walletData['balance'] ?? 0.0).toStringAsFixed(2)}'
                        : '••••••',
                      style: GoogleFonts.poppins(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildBalanceInfo(
                            'this_week_earnings'.tr(),
                            isBalanceVisible 
                              ? '€${(walletData['thisWeekEarnings'] ?? 0.0).toStringAsFixed(2)}'
                              : '••••',
                            Icons.trending_up,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildBalanceInfo(
                            'last_week_earnings'.tr(),
                            isBalanceVisible 
                              ? '€${(walletData['lastWeekEarnings'] ?? 0.0).toStringAsFixed(2)}'
                              : '••••',
                            Icons.trending_down,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              
              // Show warning if balance is below -50€
              if ((walletData['balance'] ?? 0.0) < -45.0) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.orange[50],
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.orange[300]!,
                      width: 2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.orange[700],
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'important_warning'.tr(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.orange[900],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'negative_balance_warning'.tr(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    color: Colors.orange[800],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () {
                            _showNegativeBalanceInfoDialog();
                          },
                          icon: Icon(
                            Icons.info_outline,
                            color: Colors.orange[700],
                            size: 18,
                          ),
                          label: Text(
                            'learn_more'.tr(),
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.orange[700],
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            backgroundColor: Colors.orange[100],
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              
              const SizedBox(height: 24),
              
              // Quick Actions
              Row(
                children: [
                  Expanded(
                    child: _buildWithdrawButton(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildActionButton(
                      'history'.tr(),
                      Icons.history,
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const WithdrawHistoryPage(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 24),
              
              // Period Filter
              Row(
                children: [
                  _buildPeriodChip('This Week', selectedPeriod == 'This Week'),
                  const SizedBox(width: 8),
                  _buildPeriodChip('Last Week', selectedPeriod == 'Last Week'),
                  const SizedBox(width: 8),
                  _buildPeriodChip('All Time', selectedPeriod == 'All Time'),
                ],
              ),
              
              const SizedBox(height: 20),
              
              // Transactions List
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredTransactions.length,
                itemBuilder: (context, index) {
                  final transaction = filteredTransactions[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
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
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: (transaction['color'] as Color).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Icon(
                            transaction['icon'] as IconData,
                            color: transaction['color'] as Color,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _translateDescription(transaction['description'] ?? ''),
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${transaction['date']} • ${transaction['time']}',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              isBalanceVisible 
                                ? (transaction['amount'] ?? '€0.00')
                                : '••••',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isBalanceVisible 
                                  ? (transaction['color'] as Color)
                                  : Colors.grey[600],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green[50],
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.green[300]!),
                              ),
                              child: Text(
                                transaction['status'] ?? 'unknown'.tr(),
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.green[700],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              
              // Bottom padding
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBalanceInfo(String label, String amount, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: Colors.white.withValues(alpha: 0.8),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            amount,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(String label, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 24,
              color: const Color(0xFF99CFCF),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWithdrawButton() {
    final balance = walletData['balance'] ?? 0.0;
    final isDisabled = balance < 0;
    
    return GestureDetector(
      onTap: isDisabled ? () {
        // Show warning if user tries to click when balance is negative
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'cannot_withdraw_negative_balance'.tr(),
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      } : () {
        _showWithdrawDialog();
      },
      child: Opacity(
        opacity: isDisabled ? 0.5 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDisabled ? Colors.grey[300]! : Colors.grey[200]!,
            ),
          ),
          child: Column(
            children: [
              Icon(
                Icons.account_balance,
                size: 24,
                color: isDisabled ? Colors.grey[400] : const Color(0xFF99CFCF),
              ),
              const SizedBox(height: 8),
              Text(
                'withdraw'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDisabled ? Colors.grey[400] : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodChip(String period, bool isSelected) {
    return GestureDetector(
      onTap: () {
        setState(() {
          selectedPeriod = period;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected 
              ? const Color(0xFF99CFCF) 
              : Colors.grey[100],
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected 
                ? const Color(0xFF99CFCF) 
                : Colors.grey[300]!,
          ),
        ),
        child: Text(
          _getPeriodLabel(period),
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isSelected ? Colors.white : Colors.grey[600],
          ),
        ),
      ),
    );
  }

  void _showWithdrawDialog() {
    // Check if balance is negative
    final balance = walletData['balance'] ?? 0.0;
    if (balance < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'cannot_withdraw_negative_balance'.tr(),
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }
    
    final TextEditingController amountController = TextEditingController();
    Map<String, dynamic>? selectedBankAccount;
    List<Map<String, dynamic>> bankAccounts = [];
    bool isLoadingBanks = true;
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            // Load bank accounts when dialog opens
            if (isLoadingBanks) {
              _loadBankAccounts().then((accounts) {
                if (mounted) {
                  setState(() {
                    bankAccounts = accounts;
                    isLoadingBanks = false;
                    if (accounts.isNotEmpty) {
                      selectedBankAccount = accounts.first;
                    }
                  });
                }
              });
            }
            
            return AlertDialog(
              title: Text(
                'withdraw_funds'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Text(
                  '${'available_balance_label'.tr()}: ${isBalanceVisible ? '€${(walletData['balance'] ?? 0.0).toStringAsFixed(2)}' : '••••••'}',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    color: Colors.grey[600],
                  ),
                ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      decoration: InputDecoration(
                        labelText: 'amount'.tr(),
                        hintText: 'enter_amount_to_withdraw'.tr(),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        suffixIcon: TextButton(
                          onPressed: () {
                            // Extract numeric value from balance (remove € symbol)
                            final balance = walletData['balance'] ?? 0.0;
                            final numericValue = balance.toStringAsFixed(2);
                            amountController.text = numericValue;
                          },
                          child: Text(
                            'all_amount'.tr(),
                            style: GoogleFonts.poppins(
                              color: const Color(0xFF99CFCF),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    if (isLoadingBanks)
                      const Center(
                        child: CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF99CFCF)),
                        ),
                      )
                    else if (bankAccounts.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.orange[50],
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.orange[300]!),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.warning, color: Colors.orange[600], size: 20),
                            const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'no_bank_account_found'.tr(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.orange[700],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      )
                    else ...[
                      Text(
                        'select_bank_account'.tr(),
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...bankAccounts.map((account) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              selectedBankAccount = account;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: selectedBankAccount == account 
                                ? const Color(0xFF99CFCF).withValues(alpha: 0.1)
                                : Colors.grey[50],
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: selectedBankAccount == account 
                                  ? const Color(0xFF99CFCF)
                                  : Colors.grey[300]!,
                                width: 2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Radio<Map<String, dynamic>>(
                                  value: account,
                                  groupValue: selectedBankAccount,
                                  onChanged: (value) {
                                    setState(() {
                                      selectedBankAccount = value;
                                    });
                                  },
                                  activeColor: const Color(0xFF99CFCF),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        account['bank_name'] ?? 'unknown_bank'.tr(),
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      Text(
                                        '${account['account_holder'] ?? 'unknown'.tr()} • ${account['iban'] ?? 'no_iban'.tr()}',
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
                          ),
                        ),
                      )),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'cancel'.tr(),
                    style: GoogleFonts.poppins(
                      color: Colors.grey[600],
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: bankAccounts.isEmpty ? null : () async {
                    if (selectedBankAccount != null) {
                      await _submitWithdrawRequest(
                        amountController.text,
                        selectedBankAccount!,
                      );
                      Navigator.pop(context);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF99CFCF),
                    foregroundColor: Colors.white,
                  ),
                  child: Text(
                    'withdraw'.tr(),
                    style: GoogleFonts.poppins(),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<List<Map<String, dynamic>>> _loadBankAccounts() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return [];

      final response = await Supabase.instance.client
          .from('profiles')
          .select('bank_name, account_holder, iban')
          .eq('id', user.id)
          .single();

      final bankName = response['bank_name'] as String?;
      final accountHolder = response['account_holder'] as String?;
      final iban = response['iban'] as String?;

      // Check if bank details exist
      if (bankName == null && accountHolder == null && iban == null) {
        return [];
      }

      // Create single bank account
      final accounts = <Map<String, dynamic>>[];
      accounts.add({
        'bank_name': bankName ?? 'unknown_bank'.tr(),
        'account_holder': accountHolder ?? 'unknown'.tr(),
        'iban': iban ?? 'no_iban'.tr(),
        'swift': '', // Not available in current schema
        'account_number': '', // Not available in current schema
      });

      return accounts;
    } catch (e) {
      debugPrint('Error loading bank accounts: $e');
      return [];
    }
  }

  Future<void> _submitWithdrawRequest(String amountText, Map<String, dynamic> selectedBankAccount) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final amount = double.tryParse(amountText);
      if (amount == null || amount <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'please_enter_valid_amount'.tr(),
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final balance = walletData['balance'] ?? 0.0;
      
      // Check if balance is negative
      if (balance < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'cannot_withdraw_negative_balance'.tr(),
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }
      
      if (amount > balance) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'insufficient_balance'.tr(),
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Start transaction to create withdraw request and update balance
      final response = await Supabase.instance.client.rpc('create_withdraw_request', params: {
        'p_driver_id': user.id,
        'p_amount': amount,
        'p_bank_name': selectedBankAccount['bank_name'],
        'p_account_holder': selectedBankAccount['account_holder'],
        'p_iban': selectedBankAccount['iban'],
        'p_swift': selectedBankAccount['swift'],
        'p_account_number': selectedBankAccount['account_number'],
      });

      if (mounted) {
        if (response['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'withdrawal_request_submitted'.tr().replaceAll('{amount}', amount.toStringAsFixed(2)),
                style: GoogleFonts.poppins(),
              ),
              backgroundColor: const Color(0xFF99CFCF),
            ),
          );
          
          // Refresh wallet data
          _loadWalletData();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Error: ${response['error'] ?? 'Unknown error'}',
                style: GoogleFonts.poppins(),
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${'error_submitting_withdrawal'.tr()}: $e',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showNegativeBalanceInfoDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(
                Icons.info_outline,
                color: Colors.orange[700],
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'negative_balance_info'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'what_does_this_mean'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'negative_balance_description'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.grey[700],
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'what_you_need_to_do'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 12),
                _buildInfoItem(
                  Icons.directions_car,
                  'continue_driving'.tr(),
                  'continue_driving_desc'.tr(),
                ),
                const SizedBox(height: 12),
                _buildInfoItem(
                  Icons.account_balance_wallet,
                  'monitor_your_balance'.tr(),
                  'monitor_your_balance_desc'.tr(),
                ),
                const SizedBox(height: 12),
                _buildInfoItem(
                  Icons.contact_support,
                  'contact_support_wallet'.tr(),
                  'contact_support_wallet_desc'.tr(),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.blue[200]!,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        color: Colors.blue[700],
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'negative_balance_tip'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: Colors.blue[900],
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'close'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF99CFCF),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'got_it'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildInfoItem(IconData icon, String title, String description) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.orange[100],
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: Colors.orange[700],
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: Colors.grey[600],
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
