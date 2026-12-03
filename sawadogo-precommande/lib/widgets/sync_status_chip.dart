import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/sync_meta.dart';
import '../providers/sync_provider.dart';

/// Pastille d'état de synchronisation globale (tableau de bord).
class SyncStatusChip extends StatelessWidget {
  final VoidCallback? onTap;
  const SyncStatusChip({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SyncProvider>();
    final (IconData icon, String label, Color color) = !s.cloudConfigured
        ? (Icons.cloud_off_outlined, 'Mode local', const Color(0xFF7A7466))
        : s.running
            ? (Icons.sync, 'Synchronisation…', const Color(0xFF8A6A1F))
            : !s.online
                ? (Icons.wifi_off, 'Hors ligne', const Color(0xFF7A7466))
                : s.counts.conflicts > 0
                    ? (Icons.warning_amber_rounded,
                        '${s.counts.conflicts} conflit(s)',
                        const Color(0xFFB3261E))
                    : s.counts.errors > 0
                        ? (Icons.error_outline, '${s.counts.errors} erreur(s)',
                            const Color(0xFFB3261E))
                        : s.counts.pending > 0
                            ? (Icons.cloud_upload_outlined,
                                '${s.counts.pending} en attente',
                                const Color(0xFF8A6A1F))
                            : (Icons.cloud_done_outlined, 'Synchronisé',
                                const Color(0xFF1B6B3A));
    return ActionChip(
      onPressed: onTap,
      avatar: Icon(icon, size: 16, color: color),
      label: Text(label, style: TextStyle(color: color, fontSize: 12.5)),
    );
  }
}

/// Icône d'état d'un élément (liste des produits).
class ItemSyncIcon extends StatelessWidget {
  final SyncStatus status;
  const ItemSyncIcon(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String tip) = switch (status) {
      SyncStatus.synced => (
          Icons.cloud_done_outlined,
          const Color(0xFF1B6B3A),
          'Synchronisé'
        ),
      SyncStatus.pending => (
          Icons.cloud_upload_outlined,
          const Color(0xFF8A6A1F),
          'En attente d\'envoi'
        ),
      SyncStatus.error => (
          Icons.error_outline,
          const Color(0xFFB3261E),
          'Erreur de synchronisation'
        ),
      SyncStatus.conflict => (
          Icons.warning_amber_rounded,
          const Color(0xFFB3261E),
          'Conflit à résoudre'
        ),
    };
    return Tooltip(message: tip, child: Icon(icon, size: 18, color: color));
  }
}
