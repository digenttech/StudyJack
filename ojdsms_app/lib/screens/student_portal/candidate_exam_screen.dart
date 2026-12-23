import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_provider.dart';
import '../../widgets/common_widgets.dart';

class CandidateExamScreen extends StatelessWidget {
  const CandidateExamScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Candidate Exam Portal'),
        actions: [
          TextButton.icon(
            onPressed: auth.logout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Logout'),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: AppCard(
              child: EmptyState(
                icon: Icons.assignment_outlined,
                title: 'Welcome, ${auth.user?.name ?? 'Candidate'}',
                subtitle: 'Your live exam paper connects via /api/v1/candidate-portal. Please contact your branch if your exam has not been activated yet.',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

