//
//  FlowLayoutTests.swift
//  Reusable
//

import SwiftUI
import Testing
@testable import UI

@Suite("FlowLayout")
@MainActor
struct FlowLayoutTests {
  /// Места элементов внутри раскладки; у раскладки — её размер.
  private final class Frames {
    var items: [Int: CGRect] = [:]
    var size: CGSize = .zero
  }

  /// Раскладывает элементы в контейнере шириной `width` и возвращает их места по порядку.
  private func lay<Item: View> (_ layout: FlowLayout, width: CGFloat, _ items: [Item]) throws -> (items: [CGRect], size: CGSize) {
    let frames = Frames()
    let flow = layout {
      ForEach(items.indices, id: \.self) { index in
        items[index].background {
          GeometryReader { proxy in
            let _ = frames.items[index] = proxy.frame(in: .named("flow"))
            Color.clear
          }
        }
      }
    }
    .background {
      GeometryReader { proxy in
        let _ = frames.size = proxy.size
        Color.clear
      }
    }
    .coordinateSpace(.named("flow"))
    .frame(width: width)
    .frame(minHeight: 1)  // пустую картинку ImageRenderer не рисует

    let renderer = ImageRenderer(content: flow)
    _ = try #require(renderer.cgImage)
    return (try items.indices.map { try #require(frames.items[$0]) }, frames.size)
  }

  private func box (_ width: CGFloat, _ height: CGFloat = 20) -> some View {
    Color.black.frame(width: width, height: height)
  }

  /// Гибкий элемент: сам по себе `ideal` в ширину, а в узком месте сжимается и растёт вниз, как текст с переносом.
  private struct Wrapping: View {
    let ideal: CGFloat

    var body: some View {
      Lines(ideal: ideal) { Color.black }
    }

    private struct Lines: Layout {
      let ideal: CGFloat

      func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(ideal, proposal.width ?? ideal)
        return CGSize(width: width, height: 20 * (ideal / width).rounded(.up))
      }

      func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
      }
    }
  }

  @Test("без параметров: слева направо, ряд прижат влево и вверх, ширина — вся предложенная")
  func rows () throws {
    let result = try lay(FlowLayout(), width: 100, [box(40), box(40, 30), box(50), box(20)])
    #expect(result.items == [
      CGRect(x: 0, y: 0, width: 40, height: 20),
      CGRect(x: 48, y: 0, width: 40, height: 30),
      CGRect(x: 0, y: 38, width: 50, height: 20),
      CGRect(x: 58, y: 38, width: 20, height: 20),
    ])
    #expect(result.size == CGSize(width: 100, height: 58))
  }

  @Test("ряд ровно по ширине не переносится, на точку шире — переносится")
  func exactFit () throws {
    let fits = try lay(FlowLayout(spacing: 10), width: 100, [box(45), box(45)])
    #expect(fits.items.map(\.minY) == [0, 0])
    let wraps = try lay(FlowLayout(spacing: 10), width: 100, [box(45), box(46)])
    #expect(wraps.items.map(\.minY) == [0, 30])
    #expect(wraps.items.map(\.minX) == [0, 0])
  }

  @Test("по центру: каждый ряд посередине ширины, элементы ряда — посередине его высоты")
  func center () throws {
    let result = try lay(FlowLayout(alignment: .center, spacing: 10), width: 100, [box(30), box(40, 40), box(60)])
    #expect(result.items == [
      CGRect(x: 10, y: 10, width: 30, height: 20),
      CGRect(x: 50, y: 0, width: 40, height: 40),
      CGRect(x: 20, y: 50, width: 60, height: 20),
    ])
    #expect(result.size == CGSize(width: 100, height: 70))
  }

  @Test("справа и по низу")
  func bottomTrailing () throws {
    let result = try lay(FlowLayout(alignment: .bottomTrailing, spacing: 10), width: 100, [box(30), box(40, 40), box(60)])
    #expect(result.items == [
      CGRect(x: 20, y: 20, width: 30, height: 20),
      CGRect(x: 60, y: 0, width: 40, height: 40),
      CGRect(x: 40, y: 50, width: 60, height: 20),
    ])
  }

  @Test("по базовой линии: свои линии элементов — на одной высоте, ряд вмещает всех")
  func baseline () throws {
    let line = { (height: CGFloat, baseline: CGFloat) in
      Color.black.frame(width: 20, height: height).alignmentGuide(.firstTextBaseline) { _ in baseline }
    }
    let layout = FlowLayout(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline), spacing: 10)
    let result = try lay(layout, width: 100, [line(20, 15), line(40, 30), line(40, 10)])
    #expect(result.items.map(\.minY) == [15, 0, 20])
    #expect(result.size.height == 60)
  }

  @Test("limitsItemWidth: элемент шире контейнера сжимается до его ширины и растёт вниз", arguments: [Alignment.topLeading, .center])
  func wideShrinks (alignment: Alignment) throws {
    let result = try lay(FlowLayout(alignment: alignment, spacing: 10, limitsItemWidth: true), width: 100, [
      AnyView(box(30)), AnyView(Wrapping(ideal: 250)), AnyView(box(100)),
    ])
    #expect(result.items[1] == CGRect(x: 0, y: 30, width: 100, height: 60))
    #expect(result.items[2] == CGRect(x: 0, y: 100, width: 100, height: 20))
    #expect(result.size == CGSize(width: 100, height: 120))
  }

  @Test("без limitsItemWidth элемент шире контейнера сохраняет свою ширину")
  func wideKeeps () throws {
    let result = try lay(FlowLayout(spacing: 10), width: 100, [AnyView(box(30)), AnyView(Wrapping(ideal: 250)), AnyView(box(30))])
    #expect(result.items == [
      CGRect(x: 0, y: 0, width: 30, height: 20),
      CGRect(x: 0, y: 30, width: 250, height: 20),
      CGRect(x: 0, y: 60, width: 30, height: 20),
    ])
  }

  @Test("первый элемент шире контейнера стоит без отступа сверху")
  func wideFirst () throws {
    let result = try lay(FlowLayout(spacing: 10), width: 100, [box(150), box(30)])
    #expect(result.items == [
      CGRect(x: 0, y: 0, width: 150, height: 20),
      CGRect(x: 0, y: 30, width: 30, height: 20),
    ])
    #expect(result.size == CGSize(width: 100, height: 50))
  }

  @Test("гибкий элемент, которому места хватает, на всю ширину не растягивается", arguments: [false, true])
  func flexible (limitsItemWidth: Bool) throws {
    let field = Color.black.frame(minWidth: 10, idealWidth: 40, maxWidth: .infinity, minHeight: 20, maxHeight: 20)
    let result = try lay(FlowLayout(spacing: 10, limitsItemWidth: limitsItemWidth), width: 100, [field, field])
    #expect(result.items.map(\.width) == [40, 40])
    #expect(result.items.map(\.minX) == [0, 50])
  }

  @Test("пустая раскладка высоты не занимает")
  func empty () throws {
    #expect(try lay(FlowLayout(), width: 100, [Color]()).size.height == 0)
  }
}
