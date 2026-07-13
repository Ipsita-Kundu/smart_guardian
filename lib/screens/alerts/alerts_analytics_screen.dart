import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

class AlertsAnalyticsScreen extends StatefulWidget {
  const AlertsAnalyticsScreen({super.key});

  @override
  State<AlertsAnalyticsScreen> createState() => _AlertsAnalyticsScreenState();
}

class _AlertsAnalyticsScreenState extends State<AlertsAnalyticsScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isLoading = true;
  List<BarChartGroupData> _chartData = [];
  Map<int, int> _hourlyCounts = {};

  @override
  void initState() {
    super.initState();
    _fetchAndProcessData();
  }

  Future<void> _fetchAndProcessData() async {
    try {
      // Fetch alerts from the last 24 hours
      final now = DateTime.now();
      final last24Hours = now.subtract(const Duration(hours: 24));

      final querySnapshot = await _firestore
          .collection('alerts')
          .where('timestamp', isGreaterThan: last24Hours)
          .get();

      final Map<int, int> counts = {};
      // Initialize all hours with 0
      for (int i = 0; i < 24; i++) {
        counts[i] = 0;
      }

      for (var doc in querySnapshot.docs) {
        final data = doc.data();
        final timestamp = data['timestamp'];
        if (timestamp != null) {
          DateTime dt;
          if (timestamp is Timestamp) {
            dt = timestamp.toDate();
          } else if (timestamp is String) {
            dt = DateTime.parse(timestamp);
          } else {
            continue;
          }
          
          // We want to show the trend over the last 24 hours relative to "now"
          // Or just 0-23 hours of the current day. Let's do hour of day for simplicity.
          counts[dt.hour] = (counts[dt.hour] ?? 0) + 1;
        }
      }

      setState(() {
        _hourlyCounts = counts;
        _chartData = counts.entries.map((e) {
          return BarChartGroupData(
            x: e.key,
            barRods: [
              BarChartRodData(
                toY: e.value.toDouble(),
                color: Colors.redAccent,
                width: 12,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          );
        }).toList();
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Analytics Error: $e");
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text("Alert Trends (Last 24h)"),
        backgroundColor: Colors.transparent,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text(
                    "Alert Frequency by Hour",
                    style: TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 30),
                  Expanded(
                    child: BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        maxY: (_hourlyCounts.values.isEmpty ? 5 : _hourlyCounts.values.reduce((a, b) => a > b ? a : b).toDouble() + 2),
                        barTouchData: BarTouchData(
                          enabled: true,
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipColor: (_) => Colors.blueGrey,
                            getTooltipItem: (group, groupIndex, rod, rodIndex) {
                              return BarTooltipItem(
                                "${group.x}:00\n${rod.toY.toInt()} Alerts",
                                const TextStyle(color: Colors.white),
                              );
                            },
                          ),
                        ),
                        titlesData: FlTitlesData(
                          show: true,
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (value, meta) {
                                if (value % 4 == 0) {
                                  return Text("${value.toInt()}h", style: const TextStyle(color: Colors.white54, fontSize: 10));
                                }
                                return const SizedBox();
                              },
                            ),
                          ),
                          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        ),
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        barGroups: _chartData,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Card(
                    color: Color(0xFF1E1E1E),
                    child: Padding(
                      padding: EdgeInsets.all(15),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(Icons.lightbulb, color: Colors.yellow, size: 20),
                              SizedBox(width: 10),
                              Text("Insight", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          SizedBox(height: 10),
                          Text(
                            "Use this data to identify high-risk periods. If alerts peak at specific hours, consider reinforcing security measures during those times.",
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
