import 'package:flutter/material.dart';

import '../../../utils/responsive.dart';

/// Column widths shared by the documents table header and its rows, so both
/// stay aligned. The name column takes whatever space is left.
class DocumentColumns {
  /// [width] is the space available for the row, without [rowPadding].
  const DocumentColumns(double width) : compact = width < 560;

  /// Narrow layout: short dates and no "created by" column.
  final bool compact;

  double get creationDate => compact ? 60 : 100;
  double get renovationDate => compact ? 65 : 110;
  double get createdBy => compact ? 0 : 94;
  double get observations => 30;
  double get menu => compact ? 25 : 40;

  static EdgeInsets rowPadding(BuildContext context) =>
      Responsive.isMobile(context)
      ? const EdgeInsets.only(left: 20.0, right: 17.0)
      : const EdgeInsets.symmetric(horizontal: 55.0);
}
