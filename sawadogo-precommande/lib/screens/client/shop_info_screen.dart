import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../services/whatsapp_service.dart';
import '../../utils/theme.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/dialogs.dart';

class ShopInfoScreen extends StatelessWidget {
  const ShopInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>().settings;
    final accent = Theme.of(context).colorScheme.secondary;

    Widget block(IconData icon, String title, String body) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: accent),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 15)),
                      const SizedBox(height: 6),
                      Text(body, style: const TextStyle(height: 1.45)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Informations')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 8),
          Center(child: BrandLogo(settings: s, scale: 1.3)),
          const SizedBox(height: 20),
          Text(s.description,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.5)),
          const SizedBox(height: 20),
          block(Icons.local_shipping_outlined, 'Livraison', s.deliveryInfo),
          const SizedBox(height: 10),
          block(Icons.flight_takeoff, 'Transport aérien', s.airFreightDelay),
          const SizedBox(height: 10),
          block(Icons.directions_boat_outlined, 'Transport maritime',
              s.seaFreightDelay),
          const SizedBox(height: 10),
          block(Icons.assignment_outlined, 'Conditions de précommande',
              s.preorderTerms),
          const SizedBox(height: 10),
          block(Icons.phone_outlined, 'WhatsApp', s.whatsappNumber),
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppTheme.whatsappGreen),
            onPressed: () async {
              final ok = await WhatsappService.contactShop(s);
              if (!ok && context.mounted) {
                showMessage(context, 'WhatsApp est introuvable.', error: true);
              }
            },
            icon: const Icon(Icons.chat),
            label: const Text('Nous écrire sur WhatsApp'),
          ),
        ],
      ),
    );
  }
}
