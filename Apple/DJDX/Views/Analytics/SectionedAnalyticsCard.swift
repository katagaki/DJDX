import SwiftUI

protocol SectionedAnalyticsCard: Hashable, RawRepresentable<String> {
    var section: AnalyticsSection { get }
}

extension View {
    @ViewBuilder
    func sectionedCardDraggable<Card: SectionedAnalyticsCard>(
        _ cardType: Card,
        editing: Bool,
        draggedCard: Binding<Card?>,
        cardOrder: Binding<[Card]>,
        onReorder: @escaping () -> Void
    ) -> some View {
        if editing {
            self
                .opacity(draggedCard.wrappedValue == cardType ? 0.4 : 1.0)
                .onDrag {
                    draggedCard.wrappedValue = cardType
                    return NSItemProvider(object: cardType.rawValue as NSString)
                }
                .onDrop(of: [.text], delegate: SectionedCardReorderDropDelegate(
                    target: cardType,
                    cards: cardOrder,
                    draggedCard: draggedCard,
                    onReorder: onReorder
                ))
        } else {
            self
        }
    }
}

struct SectionedCardReorderDropDelegate<Card: SectionedAnalyticsCard>: DropDelegate {
    let target: Card
    @Binding var cards: [Card]
    @Binding var draggedCard: Card?
    let onReorder: () -> Void

    func dropUpdated(info _: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info _: DropInfo) -> Bool {
        draggedCard = nil
        onReorder()
        return true
    }

    func dropEntered(info _: DropInfo) {
        guard let draggedCard, draggedCard != target else { return }
        // Only reorder within the same section so cards can't jump between sections.
        guard draggedCard.section == target.section else { return }
        guard let fromIndex = cards.firstIndex(of: draggedCard),
              let toIndex = cards.firstIndex(of: target) else { return }

        withAnimation(.snappy(duration: 0.3)) {
            cards.move(
                fromOffsets: IndexSet(integer: fromIndex),
                toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
            )
        }
    }
}
