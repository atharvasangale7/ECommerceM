import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:doctorx/DeliveryBoyPanel/DeliveryConfirmationPage.dart';
import 'package:doctorx/Pages/ScannerScreen.dart';
import 'package:doctorx/Pages/Signup.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class DeliveryBoyPanel extends StatelessWidget {
  const DeliveryBoyPanel({super.key});

  // Status color mapping
  Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'delivered':
        return Colors.green;
      case 'shipped':
        return Colors.orange;
      case 'cancelled':
        return Colors.red;
      case 'pending':
        return Colors.blueGrey;
      case 'accepted':
        return Colors.teal;
      case 'packed':
        return Colors.blue;
      case 'out for delivery':
        return Colors.deepPurple;
      default:
        return Colors.grey;
    }
  }

  // Button styling
  ButtonStyle deliveryButtonStyle(Color color) {
    return ElevatedButton.styleFrom(
      backgroundColor: color,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500),
    );
  }

  // Navigation helpers
  void navigateToScanner(BuildContext context) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => Scannerscreen()));
  }

  void navigateToSignup(BuildContext context) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => SignupApp()));
  }

  // Send OTP via Cloud Function
  Future<bool> sendDeliveryOtp(String orderId, BuildContext context) async {
    try {
      final HttpsCallable sendOtpCallable = FirebaseFunctions.instanceFor(
        region: 'us-central1',
      ).httpsCallable('sendNotification');

      final result = await sendOtpCallable.call({
        'type': 'otp', // Important: tells the function to generate OTP
        'orderId': orderId,
        'title': 'Delivery OTP',
        'message': 'Your OTP for delivery is',
      });

      final data = result.data as Map<String, dynamic>;
      final success = data['success'] == true;
      final otp = data['otp'] ?? '';

      if (success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("OTP sent successfully: $otp"),
            backgroundColor: Colors.green,
          ),
        );
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to send OTP."),
            backgroundColor: Colors.red,
          ),
        );
      }

      return success;
    } catch (e) {
      debugPrint('❌ Error calling sendNotification: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to send OTP: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Delivery Panel", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.indigo,
        centerTitle: true,
        elevation: 4,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => navigateToSignup(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.document_scanner, color: Colors.white),
            onPressed: () => navigateToScanner(context),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.2,
            colors: [
              Color(0xFFFDE8D4),
              Color(0xFFFAD5D5),
              Color(0xFFE4E0F5),
              Color(0xFFDEE6F6),
            ],
          ),
        ),
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('orders')
              .where('status', whereIn: ['shipped', 'packed', 'out for delivery'])
              .orderBy('timestamp', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return Center(
                child: Text("No deliveries assigned yet.", style: GoogleFonts.poppins(fontSize: 16)),
              );
            }

            final deliveries = snapshot.data!.docs;

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: deliveries.length,
              itemBuilder: (context, index) {
                final delivery = deliveries[index];
                final data = delivery.data() as Map<String, dynamic>;

                final name = data['userName']?.toString() ?? 'Customer';
                final phone = data['phone']?.toString() ?? '';
                final status = data['status']?.toString() ?? 'unknown';
                final date = (data['timestamp'] as Timestamp).toDate();
                final items = data['items'] as List<dynamic>;

                double total = 0.0;
                List<String> productNames = [];
                List<String> productPrices = [];
                List<int> productQuantities = [];

                for (var item in items) {
                  final price = item['price'] ?? 0;
                  final quantity = item['quantity'] ?? 0;
                  total += (price * quantity).toDouble();
                  productNames.add(item['name'] ?? 'No name');
                  productPrices.add('₹$price');
                  productQuantities.add(quantity);
                }

                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 5,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Customer: $name", style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text("Phone: $phone", style: GoogleFonts.poppins(fontSize: 13)),
                        Text("Address: ${data['address'] ?? 'No address'}", style: GoogleFonts.poppins(fontSize: 13)),
                        const Divider(height: 20),
                        for (int i = 0; i < items.length; i++) ...[
                          Text("Product: ${productNames[i]}", style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500)),
                          Text("Price: ${productPrices[i]}", style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[700])),
                          Text("Quantity: ${productQuantities[i]}", style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[700])),
                          if (i != items.length - 1) const Divider(height: 10),
                        ],
                        const Divider(height: 10),
                        Text("Total: ₹${total.toStringAsFixed(2)}", style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                "Order Date: ${date.toLocal().toString().substring(0, 10)}",
                                style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[600]),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Chip(
                              label: Text(status, style: GoogleFonts.poppins(fontSize: 12, color: Colors.white)),
                              backgroundColor: getStatusColor(status),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Status-based buttons
                        if (status.toLowerCase() == 'shipped') ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                await FirebaseFirestore.instance.collection('orders').doc(delivery.id).update({'status': 'packed'});
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text("Order marked as Packed."), backgroundColor: Colors.blue),
                                  );
                                }
                              },
                              icon: const Icon(Icons.inventory),
                              label: const Text("Mark as Packed"),
                              style: deliveryButtonStyle(Colors.blue),
                            ),
                          ),
                        ] else if (status.toLowerCase() == 'packed') ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                await FirebaseFirestore.instance.collection('orders').doc(delivery.id).update({'status': 'out for delivery'});
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text("Order marked as Out for Delivery."), backgroundColor: Colors.deepPurple),
                                  );
                                }
                              },
                              icon: const Icon(Icons.local_shipping),
                              label: const Text("Mark as Out for Delivery"),
                              style: deliveryButtonStyle(Colors.deepPurple),
                            ),
                          ),
                        ] else if (status.toLowerCase() == 'out for delivery') ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                try {
                                  // 1️⃣ Send OTP
                                  final success = await sendDeliveryOtp(delivery.id, context);
                                  if (!success) return; // stop if OTP fails

                                  // 2️⃣ Navigate to DeliveryConfirmationPage
                                  if (context.mounted) {
                                    final delivered = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => DeliveryConfirmationPage(orderId: delivery.id),
                                      ),
                                    );

                                    // 3️⃣ Show success message and update Firestore
                                    if (delivered == true && context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text("Order successfully delivered!"),
                                          backgroundColor: Colors.green,
                                        ),
                                      );

                                      await FirebaseFirestore.instance
                                          .collection('orders')
                                          .doc(delivery.id)
                                          .update({'status': 'delivered'});
                                    }
                                  }
                                } catch (e) {
                                  debugPrint("Error marking order delivered: $e");
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text("Failed to deliver order: $e"),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.check),
                              label: const Text("Mark as Delivered"),
                              style: deliveryButtonStyle(Colors.green),
                            ),
                          )
                        ],
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
