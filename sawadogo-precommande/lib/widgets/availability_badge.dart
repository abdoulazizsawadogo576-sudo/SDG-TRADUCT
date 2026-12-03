import 'package:material_ui/material_ui.dart';

import '../models/product.dart';

class AvailabilityBadge extends StatelessWidget {
  final Availability availability;
  final bool compact;
  const AvailabilityBadge(this.availability, {super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (availability) {
      Availability.inStock => (
          const Color(0xFFE7F4EC),
          const Color(0xFF1B6B3A),
          Icons.check_circle_outline
        ),
      Availability.preorder => (
          const Color(0xFFF7EFDC),
          const Color(0xFF8A6A1F),
          Icons.schedule
        ),
      Availability.unavailable => (
          const Color(0xFFF2F2F2),
          const Color(0xFF6B6B6B),
          Icons.block
        ),
    };
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 10, vertical: compact ? 3 : 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 12 : 14, color: fg),
          const SizedBox(width: 4),
          Text(
            availability.label,
            style: TextStyle(
              color: fg,
              fontSize: compact ? 10.5 : 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
