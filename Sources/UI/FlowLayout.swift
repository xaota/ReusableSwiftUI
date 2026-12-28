//
//  FlowLayout.swift
//  Reusable
//
//  Created by Rinat Ibragimov on 16.04.2026.
//

import SwiftUI

/// Элементы слева направо; не поместившийся переходит на новый ряд
public struct FlowLayout: Layout {
  /// По горизонтали — где стоят ряды в ширине контейнера, по вертикали — где элемент в высоте своего ряда
  public var alignment: Alignment
  public var spacing: CGFloat
  /// Элемент шире контейнера сжимается до его ширины: текст переносится внутри себя. Без этого он сохраняет свою ширину
  /// и выходит за край
  public var limitsItemWidth: Bool

  public init(alignment: Alignment = .topLeading, spacing: CGFloat = 8, limitsItemWidth: Bool = false) {
    self.alignment = alignment
    self.spacing = spacing
    self.limitsItemWidth = limitsItemWidth
  }

  /// Ширина — вся предложенная, высота — по рядам
  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = rows(proposal, subviews)
    return CGSize(
      width: proposal.replacingUnspecifiedDimensions().width,
      height: rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
    )
  }

  public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY

    for row in rows(proposal, subviews) {
      let x = bounds.minX + (bounds.width - (row.nextX - spacing)) * rowShift

      for item in row.items {
        item.subview.place(at: CGPoint(x: x + item.x, y: y + row.above - item.guide), proposal: item.proposal)
      }

      y += row.height + spacing
    }
  }

  /// Какая доля свободного места ряда — слева от него
  private var rowShift: CGFloat {
    switch alignment.horizontal {
    case .center: 0.5
    case .trailing: 1
    default: 0
    }
  }

  private struct Item {
    let subview: LayoutSubview
    let proposal: ProposedViewSize
    /// Место от начала ряда
    let x: CGFloat
    /// Линия выравнивания от верха элемента
    let guide: CGFloat
  }

  /// Высота ряда складывается из места над линией выравнивания и под ней
  private struct Row {
    var items: [Item] = []
    var nextX: CGFloat = 0
    var above = -CGFloat.infinity
    var below = -CGFloat.infinity

    var height: CGFloat { above + below }
  }

  private func rows(_ proposal: ProposedViewSize, _ subviews: Subviews) -> [Row] {
    let width = proposal.replacingUnspecifiedDimensions().width
    var rows: [Row] = []

    for subview in subviews {
      var itemProposal = ProposedViewSize.unspecified
      var size = subview.dimensions(in: itemProposal)

      if limitsItemWidth, let limit = proposal.width, size.width > limit {
        itemProposal.width = limit
        size = subview.dimensions(in: itemProposal)
      }

      // Перенос на новый ряд. Первый элемент начинает ряд, даже если он шире контейнера
      if rows.last.map({ $0.nextX + size.width > width }) ?? true {
        rows.append(Row())
      }

      let guide = size[alignment.vertical]
      let last = rows.count - 1
      rows[last].items.append(Item(subview: subview, proposal: itemProposal, x: rows[last].nextX, guide: guide))
      rows[last].nextX += size.width + spacing
      rows[last].above = max(rows[last].above, guide)
      rows[last].below = max(rows[last].below, size.height - guide)
    }

    return rows
  }
}

// Перестановки перетаскиванием (reorderable / reorderContainer) на tvOS нет
#if !os(tvOS)
@available(iOS 27, macOS 27, *)
extension ReorderDifference where CollectionID == ReorderableSingleCollectionIdentifier {
  /// Применяет перемещение из reorderContainer(for:) к коллекции.
  /// Для контейнеров с одной коллекцией (без секций).
  public func apply<C>(to collection: inout C)
    where C: RangeReplaceableCollection,
          C.Element: Identifiable,
          C.Element.ID == ItemID
  {
    let moving = Set(sources)
    guard !moving.isEmpty else { return }

    // Один проход: убираем перемещаемые элементы, сохраняя их порядок
    var moved: [C.Element] = []
    moved.reserveCapacity(moving.count)
    collection.removeAll { element in
      guard moving.contains(element.id) else { return false }
      moved.append(element)
      return true
    }

    switch destination.position {
    case .before(let id):
      let index = collection.firstIndex { $0.id == id } ?? collection.endIndex
      collection.insert(contentsOf: moved, at: index)
    case .end:
      collection.append(contentsOf: moved)
    }
  }
}
#endif

private struct PreviewTag: Identifiable {
  let id = UUID()
  var name: String
}

#if !os(tvOS)
@available(iOS 27, macOS 27, *)
#Preview {
  @Previewable @State var tags: [PreviewTag] = [
    "SwiftUI", "iOS", "Layout Protocol", "Flow", "Flexible", "Coding", "App Design", "Development", "Mobile"
  ].map { PreviewTag(name: $0) }

  NavigationStack {
    ScrollView {
      // Долгое нажатие на тег — и его можно перетащить на новое место
      FlowLayout(spacing: 10) {
        ForEach(tags) { tag in
          Text(tag.name)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.blue.opacity(0.1))
            .cornerRadius(20)
            .overlay(Capsule().stroke(Color.blue, lineWidth: 1))
        }
        .reorderable()
      }
      .reorderContainer(for: PreviewTag.self) { difference in
        withAnimation {
          difference.apply(to: &tags)
        }
      }
      .padding()
    }
  }
}
#endif

#Preview("По центру") {
  FlowLayout(alignment: .center, spacing: 10, limitsItemWidth: true) {
    ForEach(["Η γυναίκα", "πίνει", "νερό", "στην καφετέρια.", "Длинный текст шире экрана переносится внутри себя, а ряд остаётся по центру"], id: \.self) { text in
      Text(text)
        .font(text == "πίνει" ? .largeTitle : .title2)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.blue.opacity(0.1), in: .rect(cornerRadius: 14))
    }
  }
  .padding()
}
