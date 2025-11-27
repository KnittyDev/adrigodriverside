import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:easy_localization/easy_localization.dart';

class RidesPage extends StatefulWidget {
  const RidesPage({super.key});

  @override
  State<RidesPage> createState() => _RidesPageState();
}

class _RidesPageState extends State<RidesPage> {
  String selectedFilter = 'All';
  List<Map<String, dynamic>> completedRides = [];
  bool isLoading = false;
  
  // Statistics
  int todayRides = 0;
  int weekRides = 0;
  int monthRides = 0;

  @override
  void initState() {
    super.initState();
    _loadCompletedRides();
  }

  Future<void> _loadCompletedRides() async {
    setState(() {
      isLoading = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      // Fetch completed rides for this driver
      final response = await Supabase.instance.client
          .from('ride_requests')
          .select('*')
          .eq('driver_id', user.id)
          .eq('status', 'completed')
          .order('completed_at', ascending: false);

      setState(() {
        completedRides = response;
      });
      
      // Calculate statistics
      _calculateStatistics();
    } catch (e) {
      debugPrint('Error loading completed rides: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_load_ride_history'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  // Helper method to format date
  String _formatDate(String? dateString) {
    if (dateString == null) return 'unknown'.tr();
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return 'unknown'.tr();
    }
  }

  // Helper method to format time
  String _formatTime(String? dateString) {
    if (dateString == null) return 'unknown'.tr();
    try {
      final date = DateTime.parse(dateString);
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } catch (e) {
      return 'unknown'.tr();
    }
  }

  // Helper method to format amount
  String _formatAmount(double? amount) {
    if (amount == null) return '€0.00';
    return '€${amount.toStringAsFixed(2)}';
  }

  // Helper method to format distance
  String _formatDistance(double? distance) {
    if (distance == null) return '0 ${'km'.tr()}';
    return '${distance.toStringAsFixed(1)} ${'km'.tr()}';
  }

  // Helper method to format duration
  String _formatDuration(int? durationMinutes) {
    if (durationMinutes == null) return '0m';
    final hours = durationMinutes ~/ 60;
    final minutes = durationMinutes % 60;
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }

  // Calculate statistics for today, week, and month
  void _calculateStatistics() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekAgo = now.subtract(const Duration(days: 7));
    final monthAgo = now.subtract(const Duration(days: 30));
    
    int todayCount = 0;
    int weekCount = 0;
    int monthCount = 0;
    
    for (final ride in completedRides) {
      final completedAt = ride['completed_at'] as String?;
      if (completedAt == null) continue;
      
      try {
        final date = DateTime.parse(completedAt);
        
        // Today count
        if (date.year == today.year && date.month == today.month && date.day == today.day) {
          todayCount++;
        }
        
        // Week count
        if (date.isAfter(weekAgo)) {
          weekCount++;
        }
        
        // Month count
        if (date.isAfter(monthAgo)) {
          monthCount++;
        }
      } catch (e) {
        debugPrint('Error parsing date: $e');
      }
    }
    
    setState(() {
      todayRides = todayCount;
      weekRides = weekCount;
      monthRides = monthCount;
    });
  }

  // Mock data for completed rides (fallback)
  final List<Map<String, dynamic>> mockRides = [
    {
      'id': 'R001',
      'date': '2024-01-15',
      'time': '14:30',
      'pickup': 'Bulevar Svetog Petra Cetinjskog 15, Podgorica',
      'destination': 'Stari Grad, Budva',
      'distance': '45 km',
      'duration': '1h 15m',
      'fare': '€18.50',
      'paymentMethod': 'Cash',
      'status': 'Completed',
    },
    {
      'id': 'R002',
      'date': '2024-01-14',
      'time': '09:15',
      'pickup': 'Trg Republike 3, Podgorica',
      'destination': 'Kotor Old Town, Kotor',
      'distance': '38 km',
      'duration': '1h 05m',
      'fare': '€15.80',
      'paymentMethod': 'Card',
      'status': 'Completed',
    },
    {
      'id': 'R003',
      'date': '2024-01-13',
      'time': '16:45',
      'pickup': 'Njegoševa 12, Nikšić',
      'destination': 'Sveti Stefan, Budva',
      'distance': '52 km',
      'duration': '1h 25m',
      'fare': '€22.30',
      'paymentMethod': 'Cash',
      'status': 'Completed',
    },
    {
      'id': 'R004',
      'date': '2024-01-12',
      'time': '11:20',
      'pickup': 'Rimski Trg 7, Cetinje',
      'destination': 'Porto Montenegro, Tivat',
      'distance': '28 km',
      'duration': '45m',
      'fare': '€12.60',
      'paymentMethod': 'Card',
      'status': 'Completed',
    },
    {
      'id': 'R005',
      'date': '2024-01-11',
      'time': '19:30',
      'pickup': 'Bulevar Revolucije 45, Podgorica',
      'destination': 'Ada Bojana, Ulcinj',
      'distance': '65 km',
      'duration': '1h 35m',
      'fare': '€28.90',
      'paymentMethod': 'Cash',
      'status': 'Completed',
    },
    {
      'id': 'R006',
      'date': '2024-01-10',
      'time': '13:10',
      'pickup': 'Vuka Karadžića 8, Podgorica',
      'destination': 'Mamula Island, Herceg Novi',
      'distance': '42 km',
      'duration': '1h 10m',
      'fare': '€17.40',
      'paymentMethod': 'Card',
      'status': 'Completed',
    },
    {
      'id': 'R007',
      'date': '2024-01-09',
      'time': '08:45',
      'pickup': 'Marka Miljanova 22, Podgorica',
      'destination': 'Lovćen National Park, Cetinje',
      'distance': '35 km',
      'duration': '55m',
      'fare': '€14.20',
      'paymentMethod': 'Cash',
      'status': 'Completed',
    },
    {
      'id': 'R008',
      'date': '2024-01-08',
      'time': '15:25',
      'pickup': 'Slobode 18, Podgorica',
      'destination': 'Jaz Beach, Budva',
      'distance': '48 km',
      'duration': '1h 20m',
      'fare': '€19.80',
      'paymentMethod': 'Card',
      'status': 'Completed',
    },
    {
      'id': 'R009',
      'date': '2024-01-07',
      'time': '10:15',
      'pickup': 'Hercegovačka 5, Podgorica',
      'destination': 'Perast, Kotor',
      'distance': '41 km',
      'duration': '1h 15m',
      'fare': '€16.90',
      'paymentMethod': 'Cash',
      'status': 'Completed',
    },
    {
      'id': 'R010',
      'date': '2024-01-06',
      'time': '17:40',
      'pickup': 'Bratstva i jedinstva 33, Podgorica',
      'destination': 'Mogren Beach, Budva',
      'distance': '46 km',
      'duration': '1h 18m',
      'fare': '€18.20',
      'paymentMethod': 'Card',
      'status': 'Completed',
    },
  ];

  List<Map<String, dynamic>> get filteredRides {
    if (selectedFilter == 'All') {
      return completedRides;
    } else if (selectedFilter == 'Today') {
      final today = DateTime.now();
      return completedRides.where((ride) {
        final completedAt = ride['completed_at'] as String?;
        if (completedAt == null) return false;
        try {
          final date = DateTime.parse(completedAt);
          return date.year == today.year && date.month == today.month && date.day == today.day;
        } catch (e) {
          return false;
        }
      }).toList();
    } else if (selectedFilter == 'This Week') {
      final now = DateTime.now();
      final weekAgo = now.subtract(const Duration(days: 7));
      return completedRides.where((ride) {
        final completedAt = ride['completed_at'] as String?;
        if (completedAt == null) return false;
        try {
          final date = DateTime.parse(completedAt);
          return date.isAfter(weekAgo);
        } catch (e) {
          return false;
        }
      }).toList();
    }
    return completedRides;
  }

  String _getFilterLabel(String filter) {
    switch (filter) {
      case 'All':
        return 'all'.tr();
      case 'Today':
        return 'today'.tr();
      case 'This Week':
        return 'this_week'.tr();
      default:
        return filter;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'ride_history'.tr(),
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF99CFCF)),
              ),
            )
          : Column(
              children: [
                // Statistics cards
          Padding(
            padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          'today'.tr(),
                          todayRides.toString(),
                          Icons.today,
                          Colors.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          'this_week'.tr(),
                          weekRides.toString(),
                          Icons.calendar_view_week,
                          Colors.orange,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          'last_30_days'.tr(),
                          monthRides.toString(),
                          Icons.calendar_month,
                          Colors.green,
                        ),
                      ),
                    ],
                  ),
                ),
                // Filter buttons
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                _buildFilterChip('All', selectedFilter == 'All'),
                const SizedBox(width: 8),
                _buildFilterChip('Today', selectedFilter == 'Today'),
                const SizedBox(width: 8),
                _buildFilterChip('This Week', selectedFilter == 'This Week'),
              ],
            ),
          ),
                const SizedBox(height: 8),
          
          // Rides list
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: filteredRides.length,
              itemBuilder: (context, index) {
                final ride = filteredRides[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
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
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header with date, time, and status
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_formatDate(ride['completed_at'])} • ${_formatTime(ride['completed_at'])}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green[50],
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.green[300]!),
                                  ),
                                  child: Text(
                                    _getStatusLabel(ride['status']),
                                    style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.green[700],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _formatAmount(ride['estimated_fare']),
                                  style: GoogleFonts.poppins(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF99CFCF),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        
                        const SizedBox(height: 12),
                        Container(
                          height: 1,
                          color: Colors.grey[300],
                        ),
                        const SizedBox(height: 12),
                        
                        // Route information
                        Row(
                          children: [
                            Column(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Colors.green,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Container(
                                  width: 2,
                                  height: 20,
                                  color: Colors.grey[400],
                                ),
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ride['pickup_address'] ?? 'unknown_pickup'.tr(),
                                    style: GoogleFonts.poppins(
                                      fontSize: 14,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    ride['destination_address'] ?? 'unknown_destination'.tr(),
                                    style: GoogleFonts.poppins(
                                      fontSize: 14,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        
                        const SizedBox(height: 12),
                        
                        // Bottom row with distance, duration, and payment
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.speed,
                                  size: 16,
                                  color: Colors.grey[600],
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _formatDistance(ride['distance_km']),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Icon(
                                  Icons.access_time,
                                  size: 16,
                                  color: Colors.grey[600],
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _formatDuration(ride['estimated_duration_minutes']),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Icon(
                                  ride['payment_method']?.toString().toLowerCase() == 'cash'
                                      ? Icons.money 
                                      : Icons.credit_card,
                                  size: 16,
                                  color: ride['payment_method']?.toString().toLowerCase() == 'cash'
                                      ? Colors.green[600] 
                                      : const Color(0xFF99CFCF),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _getDisplayPaymentMethod(ride['payment_method']),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String filter, bool isSelected) {
    return GestureDetector(
      onTap: () {
        setState(() {
          selectedFilter = filter;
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
          _getFilterLabel(filter),
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isSelected ? Colors.white : Colors.grey[600],
          ),
        ),
      ),
    );
  }

  String _getDisplayPaymentMethod(String? paymentMethod) {
    if (paymentMethod == null) return 'unknown'.tr();
    
    if (paymentMethod.toLowerCase() == 'cash') {
      return 'cash'.tr();
    } else if (paymentMethod.toLowerCase() == 'online payment' || 
               paymentMethod.toLowerCase().startsWith('stripe_pi_')) {
      return 'online_payment'.tr();
    } else {
      return paymentMethod;
    }
  }

  String _getStatusLabel(String? status) {
    if (status == null) return 'unknown'.tr();
    
    if (status.toLowerCase() == 'completed') {
      return 'completed'.tr();
    }
    return status;
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            color: color,
            size: 24,
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
