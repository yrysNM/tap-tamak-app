import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';

enum LegalDoc { privacy, terms, offerClient, offerCook }

extension on LegalDoc {
  String get asset => switch (this) {
    LegalDoc.privacy => 'assets/legal/privacy-policy.txt',
    LegalDoc.terms => 'assets/legal/terms-of-use.txt',
    LegalDoc.offerClient => 'assets/legal/offer-client.txt',
    LegalDoc.offerCook => 'assets/legal/offer-cook.txt',
  };

  String get titleKey => switch (this) {
    LegalDoc.privacy => 'l_Legal_privacy',
    LegalDoc.terms => 'l_Legal_terms',
    LegalDoc.offerClient || LegalDoc.offerCook => 'l_Legal_offer',
  };
}

LegalDoc? parseLegalDoc(String? name) =>
    LegalDoc.values.where((d) => d.name == name).firstOrNull;

/// Native reader for the bundled legal documents (converted from the .docx
/// files the web app rendered with docx-preview). Works offline.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc doc;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t(doc.titleKey))),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(doc.asset),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final lines = snap.data!.split('\n');
          return SafeArea(
            top: false,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              itemCount: lines.length,
              itemBuilder: (context, i) {
                final line = lines[i];
                final heading = line.startsWith('# ');
                return Padding(
                  padding: EdgeInsets.only(top: heading ? 18 : 6),
                  child: SelectableText(
                    heading ? line.substring(2) : line,
                    style: heading
                        ? const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.heading,
                          )
                        : const TextStyle(
                            fontSize: 15,
                            height: 1.45,
                            color: AppColors.body,
                          ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
