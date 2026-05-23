// lib/models/panel_layout.dart

abstract class PanelNode {
  Map<String, dynamic> toJson();

  static PanelNode fromJson(Map<String, dynamic> json) {
    final String type = json['type'] ?? 'leaf';
    if (type == 'split') {
      return SplitNode.fromJson(json);
    } else {
      return LeafNode.fromJson(json);
    }
  }
}

class LeafNode extends PanelNode {
  final String panelType; // '3D Viewport', 'Camera Image', 'Logs Console', 'Topic Inspector', 'Workflow Controls'
  final String? topic;    // Selected topic if applicable (e.g. for Camera or Topic Inspector)

  LeafNode({
    required this.panelType,
    this.topic,
  });

  @override
  Map<String, dynamic> toJson() => {
        'type': 'leaf',
        'panelType': panelType,
        if (topic != null) 'topic': topic,
      };

  factory LeafNode.fromJson(Map<String, dynamic> json) {
    return LeafNode(
      panelType: json['panelType'] ?? 'Topic Inspector',
      topic: json['topic'],
    );
  }

  LeafNode copyWith({
    String? panelType,
    String? topic,
  }) {
    return LeafNode(
      panelType: panelType ?? this.panelType,
      topic: topic ?? this.topic,
    );
  }
}

class SplitNode extends PanelNode {
  final bool isVertical; // True = left/right splits, False = top/bottom splits
  final double ratio;    // Divider ratio between 0.0 and 1.0 (defaults to 0.5)
  final PanelNode childA;
  final PanelNode childB;

  SplitNode({
    required this.isVertical,
    this.ratio = 0.5,
    required this.childA,
    required this.childB,
  });

  @override
  Map<String, dynamic> toJson() => {
        'type': 'split',
        'isVertical': isVertical,
        'ratio': ratio,
        'childA': childA.toJson(),
        'childB': childB.toJson(),
      };

  factory SplitNode.fromJson(Map<String, dynamic> json) {
    return SplitNode(
      isVertical: json['isVertical'] ?? true,
      ratio: (json['ratio'] as num?)?.toDouble() ?? 0.5,
      childA: PanelNode.fromJson(json['childA']),
      childB: PanelNode.fromJson(json['childB']),
    );
  }

  SplitNode copyWith({
    bool? isVertical,
    double? ratio,
    PanelNode? childA,
    PanelNode? childB,
  }) {
    return SplitNode(
      isVertical: isVertical ?? this.isVertical,
      ratio: ratio ?? this.ratio,
      childA: childA ?? this.childA,
      childB: childB ?? this.childB,
    );
  }
}
