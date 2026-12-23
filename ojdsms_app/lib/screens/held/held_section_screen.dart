import 'package:flutter/material.dart';
import '../../widgets/common_widgets.dart';

class HeldSectionScreen extends StatelessWidget {
  final String title;
  final VoidCallback onGoDashboard;
  final VoidCallback onGoLeads;

  const HeldSectionScreen({
    super.key,
    required this.title,
    required this.onGoDashboard,
    required this.onGoLeads,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: AppCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const StatusBadge(label: 'On Hold', variant: BadgeVariant.warning),
                const SizedBox(height: 14),
                Text(
                  '$title Temporarily on Hold',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Dashboard, Lead, Batches, Fees, and Courses are currently active. This section has been placed on temporary hold just like the web app.',
                  style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor, height: 1.45),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton(onPressed: onGoLeads, child: const Text('Go to Enquiry')),
                    OutlinedButton(onPressed: onGoDashboard, child: const Text('Dashboard')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

