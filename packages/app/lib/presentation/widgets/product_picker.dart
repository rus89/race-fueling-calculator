// ABOUTME: Searchable dialog for choosing a product to add to the working kit.
// ABOUTME: Filters available products by name, brand, and type.
import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../theme/typography.dart';
import 'inventory_row.dart';
import 'text_input.dart';

class ProductPicker extends StatefulWidget {
  final List<Product> products;

  const ProductPicker({super.key, required this.products});

  @override
  State<ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<ProductPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final words = _query.toLowerCase().trim().split(RegExp(r'\s+'));
    final matches = widget.products.where((product) {
      final searchable = [
        product.name,
        product.brand,
        product.type.shortLabel,
      ].nonNulls.join(' ').toLowerCase();
      return words.every(searchable.contains);
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: SizedBox(
        width: 420,
        height: 480,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Add product', style: BonkType.railTitle),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              BonkTextInput(
                key: const Key('setup.product_search'),
                labelText: 'Search products',
                value: _query,
                onChanged: (query) => setState(() => _query = query),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: matches.isEmpty
                    ? Center(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            widget.products.isEmpty
                                ? 'All products are already in your kit'
                                : 'No products found',
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final product = matches[index];
                          return ListTile(
                            title: Text(product.name),
                            subtitle: Text(
                              '${product.type.shortLabel} · '
                              '${product.carbsPerServing.round()} g carbs',
                            ),
                            onTap: () => Navigator.pop(context, product.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
