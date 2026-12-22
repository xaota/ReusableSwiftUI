//
//  Onboarding.swift
//  Reusable
//
//  Created by Rinat Ibragimov on 30.11.2025.
//

import SwiftUI

public struct OnboardingPage {
  var prompt: String
  var content: () -> AnyView

  public init<V: View>(
    _ prompt: String = "",
    @ViewBuilder content: @escaping () -> V
  ) {
    self.prompt = prompt.isEmpty ? String(localized: "app:action:next", bundle: .module) : prompt
    self.content = { AnyView(content()) }
  }
}

public extension View {
  /// - Parameter height: высота листа. `.adaptive` — по текущей странице: лист меняет высоту при листании
  func onboarding (
    _ caption: String = "",
    pages: [OnboardingPage],
    action: @escaping () -> Void = {},
    storageKey: String = "app:onboarding",
    height: PresentationDetent = .fraction(0.92),
  ) -> some View {
    modifier(OnboardingController(
      caption: caption,
      pages: pages,
      action: action,
      storageKey: storageKey,
      height: height
    ))
  }
}

private struct OnboardingController: ViewModifier {
  var caption: String = ""
  var pages: [OnboardingPage]
  var action: () -> Void
  var height: PresentationDetent

  @AppStorage var finished: Bool
  @State var by: Bool = false
  /// Высота листа по текущей странице при `height == .adaptive` — её сообщает `Onboarding`
  @State private var fittedHeight: CGFloat = 0

  init(
    caption: String = "",
    pages: [OnboardingPage],
    action: @escaping () -> Void = {},
    storageKey: String,
    height: PresentationDetent
  ) {
    self.caption = caption
    self._finished = AppStorage(wrappedValue: false, storageKey)
    self.action = action
    self.pages = pages
    self.height = height
  }

  func body(content: Content) -> some View {
    let fits = height == .adaptive

    return content
      .onAppear {
        if !finished {
          by = true
        }
      }
      .sheet(isPresented: $by) {
        Group {
          if fits {
            // Без навбара: высоту листа задаёт стек самой страницы, системные отступы в неё не входят
            Onboarding(caption: caption, pages: pages, fittedHeight: $fittedHeight) {
              finished = true
              action()
            }
          } else {
            NavigationStack {
              Onboarding(caption: caption, pages: pages) {
                finished = true
                action()
              }
            }
          }
        }
        .presentationDragIndicator(.visible)
        // Пока страница не измерена — средняя высота: мера приходит до того, как лист выехал
        .presentationDetents([fits ? (fittedHeight > 0 ? .height(fittedHeight) : .medium) : height])
      }
      // .presentationSizing(.page.sticky(horizontal: false, vertical: true))
  }
}

public struct Onboarding: View {
  @Environment(\.dismiss) private var dismiss
#if !os(macOS)
  @Environment(\.verticalSizeClass) private var verticalSizeClass
#endif

  var caption: String = ""
  var pages: [OnboardingPage]
  /// Не nil — лист по высоте текущей страницы, сюда уходит нужная ему высота. Тогда вместо `TabView` свой пейджер:
  /// `TabView` занимает всё место, что ему дали, и под страницу не сжимается
  var fittedHeight: Binding<CGFloat>? = nil
  var action: () -> Void = {}

  @State var selectedIndex: Int = 0
  /// Высоты страниц по номеру — у показанной хотя бы раз
  @State private var pageHeights: [Int: CGFloat] = [:]
  /// Заголовок сверху и точки с кнопкой снизу — всё, что в листе вокруг страницы
  @State private var headerHeight: CGFloat = 0
  @State private var footerHeight: CGFloat = 0
  /// Куда листали в последний раз — с той стороны въезжает новая страница
  @State private var forward = true

  /// Место под точки пейджера внизу страницы
  static let pageIndicatorInset: CGFloat = 32

  public var body: some View {
    if let fittedHeight {
      fittedPager(height: fittedHeight)
    } else {
      tabPager
        .toolbar {
          ToolbarItem(placement: .principal) {
            captionText
          }
        }
    }
  }

  private var captionText: some View {
    Text(caption)
      .font(selectedIndex > 0 ? .callout : .title3)
      .fontWeight(.medium)
      .fontDesign(.rounded)
  }

  /// Страницы во весь лист: листаются свайпом и кнопкой, высота листа задана снаружи
  private var tabPager: some View {
    TabView(selection: $selectedIndex) {
      ForEach(Array(pages.enumerated()), id: \.offset) { index, tab in
        // Страница прокручивается: в низком окне (ландшафт iPhone) содержимое не наезжает на точки пейджера,
        // а помещающееся — стоит по центру, как без прокрутки
        ScrollView {
          tab
            .content()
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .contentMargins(.bottom, Self.pageIndicatorInset, for: .scrollContent)
        .hiddenTabBar()
        .tag(index)
      }
    }
#if os(macOS)
    .tabViewStyle(.automatic)
#else
    // в низком окне точки ложились бы поверх прокручиваемой страницы, а листает всё равно кнопка
    .tabViewStyle(.page(indexDisplayMode: isLowWindow ? .never : .automatic))
#endif
    .safeAreaInset(edge: .bottom) {
      nextButton
    }
  }

  /// Лист по высоте текущей страницы: заголовок и страница в прокрутке, под ней точки и кнопка, а лист — ровно
  /// их общей высоты. Навбара нет: его высота и отступы листа в мере не участвуют, и высота не зависит от самого листа.
  /// Части меряются по отдельности, страница — по номеру: пока старая уезжает, а новая въезжает, лист уже
  /// подгоняется под новую. Не поместилось (крупный шрифт) — лист упирается в высоту экрана, страница прокручивается
  private func fittedPager(height: Binding<CGFloat>) -> some View {
    ScrollView {
      VStack(spacing: 0) {
        captionText
          .padding(.top, 24)
          .padding(.bottom, 8)
          .onHeightChange { headerHeight = $0 }

        ZStack {
          if pages.indices.contains(selectedIndex) {
            let index = selectedIndex

            pages[index]
              .content()
              .frame(maxWidth: .infinity)
              .onHeightChange { pageHeights[index] = $0 }
              .id(index)
              .transition(.push(from: forward ? .trailing : .leading))
          }
        }
      }
    }
    .scrollBounceBehavior(.basedOnSize)
    // Точки и кнопка — не в прокрутке: страница не поместилась — кнопка всё равно на виду, а прокрутку под ней
    // размывает край, как под таб-баром
    .safeAreaBar(edge: .bottom, spacing: 0) {
      VStack(spacing: 16) {
        if pages.count > 1 && !isLowWindow {
          pageDots
        }
        nextButton
      }
      .padding(.top, 16)
      .padding(.bottom, 8)
      .onHeightChange { footerHeight = $0 }
    }
#if os(iOS)
    // Свайп листает, как в TabView; последнюю страницу закрывает только кнопка
    .simultaneousGesture(
      DragGesture(minimumDistance: 24).onEnded { value in
        let dx = value.translation.width
        guard abs(dx) > 50, abs(dx) > abs(value.translation.height) * 1.5 else { return }
        if dx < 0, selectedIndex < pages.count - 1 { go(to: selectedIndex + 1) }
        if dx > 0, selectedIndex > 0 { go(to: selectedIndex - 1) }
      }
    )
#endif
    .onChange(of: fittedValue, initial: true) {
      // Новая страница ещё не измерена — лист держит прежнюю высоту
      guard let fittedValue, fittedValue != height.wrappedValue else { return }
      withAnimation(.smooth) {
        height.wrappedValue = fittedValue
      }
    }
  }

  /// Высота листа под текущую страницу; nil — что-то ещё не измерено
  private var fittedValue: CGFloat? {
    guard headerHeight > 0, footerHeight > 0, let page = pageHeights[selectedIndex] else { return nil }
    return (headerHeight + page + footerHeight).rounded(.up)
  }

  /// Точки пейджера: VoiceOver их пропускает — листает кнопка, а её подпись и так говорит, что дальше
  private var pageDots: some View {
    HStack(spacing: 8) {
      ForEach(pages.indices, id: \.self) { index in
        Circle()
          .fill(index == selectedIndex ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
          .frame(width: 7, height: 7)
      }
    }
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private var nextButton: some View {
    if pages.indices.contains(selectedIndex) {
      ButtonPrimary(pages[selectedIndex].prompt, icon: "chevron.right", reverse: true) {
        if selectedIndex < pages.count - 1 {
          go(to: selectedIndex + 1)
        } else {
          dismiss()
          action()
        }
      }
    }
  }

  private func go(to index: Int) {
    forward = index > selectedIndex
    withAnimation {
      selectedIndex = index
    }
  }

  /// Вертикально компактное окно (ландшафт iPhone): точки не показываем — листает кнопка
  private var isLowWindow: Bool {
#if os(macOS)
    false
#else
    verticalSizeClass == .compact
#endif
  }
}

private extension View {
  /// Высота вида. Меряет подложка, а не модификатор на самом виде — как в sheetController
  func onHeightChange(_ action: @escaping (CGFloat) -> Void) -> some View {
    background {
      Color.clear
        .onGeometryChange(for: CGFloat.self) { proxy in
          proxy.size.height
        } action: {
          action($0)
        }
    }
  }
}

#Preview {
  let pages: [OnboardingPage] = [
    OnboardingPage("go to next") {
      Text("page 1")
    },
    OnboardingPage {
      Text("page 2")
    },
    OnboardingPage("finish") {
      Text("page 3")
    }
  ]

  Onboarding(caption: "Onboarding", pages: pages)

//  let previewUserDefaults = SampleData.makeAppStorageOnboarding(onboarding: false)
//
//  Text("onboarding sheet demo")
//    .onboarding()
//    .defaultAppStorage(previewUserDefaults)
}

#Preview("По высоте страницы") {
  let pages: [OnboardingPage] = [
    OnboardingPage {
      Text("short page")
        .padding()
    },
    OnboardingPage {
      VStack {
        Text("tall page")
        Rectangle()
          .fill(.blue.gradient)
          .frame(height: 240)
      }
      .padding()
    },
    OnboardingPage("finish") {
      Text("last page")
        .padding()
    }
  ]

  Color.clear
    .onboarding("Onboarding", pages: pages, storageKey: "preview:onboarding:fitted", height: .adaptive)
}
