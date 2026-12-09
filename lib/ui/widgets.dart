import 'package:flutter/material.dart';

import 'theme.dart';

/// Botão grande, de ecrã inteiro na largura, com etiqueta para o leitor de ecrã.
class BigButton extends StatelessWidget {
  final String label;
  final String? detail;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;
  final Color textColor;

  const BigButton({
    super.key,
    required this.label,
    required this.icon,
    this.detail,
    this.onTap,
    this.color = rumoCard,
    this.textColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: detail == null ? label : '$label. $detail',
        excludeSemantics: true,
        child: Material(
          color: onTap == null ? color.withValues(alpha: 0.5) : color,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 84),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  children: [
                    Icon(icon, size: 36, color: textColor),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(label,
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: textColor)),
                          if (detail != null) ...[
                            const SizedBox(height: 4),
                            Text(detail!,
                                style: TextStyle(fontSize: 16, color: textColor.withValues(alpha: 0.75))),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Semantics(
          header: true,
          child: Text(text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: rumoYellow)),
        ),
      );
}

String metres(int? mm) {
  if (mm == null) return 'livre';
  final m = mm / 1000;
  return '${m.toStringAsFixed(1).replaceAll('.', ',')} m';
}
