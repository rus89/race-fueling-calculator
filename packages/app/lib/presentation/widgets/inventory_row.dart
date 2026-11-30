// ABOUTME: Shows one selected kit product with serving information.
// ABOUTME: Exposes quantity adjustment and a named remove action.
import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'stepper.dart';

/// Short, human-readable label for a [ProductType]. Surfaces the product
/// kind in mono sublines and as the [Semantics.label] on the kind dot so
/// screen readers receive the type via text — color alone is decorative.
extension ProductTypeShortLabel on ProductType {
  String get shortLabel => switch (this) {
    ProductType.gel => 'Gel',
    ProductType.liquid => 'Liquid',
    ProductType.chew => 'Chew',
    ProductType.solid => 'Solid',
    ProductType.realFood => 'Real food',
  };
}

class InventoryRow extends StatelessWidget {
  final Product product;
  final int count;
  final ValueChanged<int> onChanged;
  final VoidCallback onRemove;

  const InventoryRow({
    super.key,
    required this.product,
    required this.count,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = product.fructoseGrams > 0
        ? '${product.glucoseGrams.round()}:${product.fructoseGrams.round()}'
        : 'single';
    final brand = product.brand;
    final name =
        brand == null ||
            brand.isEmpty ||
            product.name.toLowerCase().startsWith('${brand.toLowerCase()} ')
        ? product.name
        : '$brand ${product.name}';
    final typeLabel = product.type.shortLabel;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _KindDot(type: product.type),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: BonkType.sans(size: 13, w: FontWeight.w500),
                    ),
                    Text(
                      '${product.carbsPerServing.round()}g · $ratio · $typeLabel',
                      style: BonkType.mono(
                        size: 11,
                      ).copyWith(color: BonkTokens.ink3),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                tooltip: 'Remove ${product.name}',
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          BonkStepper(
            keyPrefix: 'inv.${product.id}',
            value: count,
            min: 1,
            onChanged: onChanged,
            semanticLabel: '$name quantity',
          ),
        ],
      ),
    );
  }
}

class _KindDot extends StatelessWidget {
  final ProductType type;
  const _KindDot({required this.type});

  @override
  Widget build(BuildContext context) {
    final color = switch (type) {
      ProductType.gel => BonkTokens.accent,
      ProductType.liquid => BonkTokens.ink2,
      ProductType.chew => BonkTokens.ink,
      ProductType.solid => BonkTokens.ink3,
      ProductType.realFood => BonkTokens.rule,
    };
    return Semantics(
      label: type.shortLabel,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
