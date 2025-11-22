import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/preferences_controller.dart';
import '../../models/cleaner_preferences.dart';

class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  final PageController _controller = PageController();
  final TextEditingController _nameController =
      TextEditingController(text: "Space Hero");

  int _currentPage = 0;
  String _selectedGoal = "Speed Runner";
  TrashMode _trashMode = TrashMode.autoDestruct;
  double _autoDelay = 30;

  final List<String> _goals = [
    "Speed Runner",
    "Story Keeper",
    "Zen Archivist",
  ];

  @override
  void dispose() {
    _controller.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _goNext() {
    if (_currentPage == 3) {
      _completeOnboarding();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  void _goBack() {
    if (_currentPage == 0) return;
    _controller.previousPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _completeOnboarding() async {
    final controller = context.read<PreferencesController>();
    final name = _nameController.text.trim().isEmpty
        ? "Space Hero"
        : _nameController.text.trim();
    await controller.completeOnboarding(
      displayName: name,
      vibe: _selectedGoal,
      trashMode: _trashMode,
      autoDestructSeconds: _trashMode == TrashMode.manualConfirm
          ? 0
          : _autoDelay.round().clamp(10, 90),
    );
  }

  Widget _buildScaffold({required Widget child}) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              Row(
                children: [
                  if (_currentPage > 0)
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new),
                      onPressed: _goBack,
                    )
                  else
                    const SizedBox(width: 48),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: (_currentPage + 1) / 4,
                      minHeight: 6,
                      backgroundColor: Colors.grey[200],
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF7F7FD5),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(child: child),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _canProceed() ? _goNext : null,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(_currentPage == 3 ? "Launch Cleaner" : "Next"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _canProceed() {
    if (_currentPage == 0) {
      return _nameController.text.trim().isNotEmpty;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: _controller,
      physics: const NeverScrollableScrollPhysics(),
      onPageChanged: (value) => setState(() => _currentPage = value),
      children: [
        _buildScaffold(
          child: _OnboardingCard(
            title: "Welcome to Image Cleaner",
            subtitle:
                "Give your cleanup alter ego a name. This is how we'll cheer for you.",
            child: TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: "Call me...",
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        _buildScaffold(
          child: _OnboardingCard(
            title: "Choose your vibe",
            subtitle: "Pick a playstyle to unlock themed quests and nudges.",
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _goals
                  .map(
                    (goal) => ChoiceChip(
                      selected: _selectedGoal == goal,
                      label: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        child: Text(goal),
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedGoal = goal),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        _buildScaffold(
          child: _OnboardingCard(
            title: "Trash style",
            subtitle:
                "Swipe left to self-destruct automatically or send everything into a review list you can clear later.",
            child: Column(
              children: [
                _ModeTile(
                  title: "Auto self-destruct",
                  description:
                      "Photos in the trash vaporize after a timer. Gives room for quick undo.",
                  icon: Icons.bolt,
                  isSelected: _trashMode == TrashMode.autoDestruct,
                  onTap: () =>
                      setState(() => _trashMode = TrashMode.autoDestruct),
                ),
                const SizedBox(height: 12),
                _ModeTile(
                  title: "Manual review list",
                  description:
                      "Stack up maybes, then delete the whole batch once you're sure.",
                  icon: Icons.fact_check,
                  isSelected: _trashMode == TrashMode.manualConfirm,
                  onTap: () =>
                      setState(() => _trashMode = TrashMode.manualConfirm),
                ),
                const SizedBox(height: 24),
                if (_trashMode == TrashMode.autoDestruct)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Self-destruct delay: ${_autoDelay.round()}s",
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Slider(
                        value: _autoDelay,
                        min: 10,
                        max: 90,
                        divisions: 8,
                        label: "${_autoDelay.round()}s",
                        onChanged: (value) =>
                            setState(() => _autoDelay = value),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        _buildScaffold(
          child: _OnboardingCard(
            title: "Ready to play?",
            subtitle:
                "We'll send playful nudges, track your wins, and keep your vibe ${_selectedGoal.toLowerCase()}.",
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SummaryRow(
                  label: "Cleaner name",
                  value: _nameController.text.trim().isEmpty
                      ? "Space Hero"
                      : _nameController.text.trim(),
                ),
                _SummaryRow(label: "Vibe", value: _selectedGoal),
                _SummaryRow(
                  label: "Trash style",
                  value: _trashMode == TrashMode.autoDestruct
                      ? "Auto self-destruct (${_autoDelay.round()}s)"
                      : "Manual review list",
                ),
                const SizedBox(height: 16),
                const Text(
                  "You can change any of this later from the Home menu.",
                  style: TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF7F7FD5), Color(0xFF86A8E7), Color(0xFF91EAE4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: Colors.white,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 18),
            child,
          ],
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.title,
    required this.description,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF7F7FD5) : Colors.grey[300]!,
            width: 2,
          ),
          color: isSelected ? const Color(0xFFEFF3FF) : Colors.white,
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF7F7FD5)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: Color(0xFF7F7FD5)),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

