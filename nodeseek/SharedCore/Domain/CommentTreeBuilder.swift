//
//  CommentTreeBuilder.swift
//  nodeseek
//

import Foundation

nonisolated struct CommentTreeNode: Equatable, Sendable {
    static let maxVisualDepth = 3

    let commentIndex: Int
    let floor: Int?
    let parentFloor: Int?
    let depth: Int
    let visualDepth: Int
    let ancestorContinuations: [Bool]
    let isLastSibling: Bool
    let hasChildren: Bool
    let displayMarkdown: String?
}

nonisolated struct CommentTreeLayout: Equatable, Sendable {
    let nodes: [CommentTreeNode]
    let nodesByCommentIndex: [Int: CommentTreeNode]
}

nonisolated enum CommentTreeBuilder {
    static func build(
        comments: [Comment],
        postID: String,
        baseURL: URL = NodeSeekSite.baseURL
    ) -> CommentTreeLayout {
        guard !comments.isEmpty else {
            return CommentTreeLayout(nodes: [], nodesByCommentIndex: [:])
        }

        let floorNumbers: [Int?] = comments.map { CommentReplyRelationParser.floorNumber(for: $0) }
        var floorToCommentIndex: [Int: Int] = [:]
        for (index, comment) in comments.enumerated() where !comment.isHot {
            if let floor = floorNumbers[index], floor > 0, floorToCommentIndex[floor] == nil {
                floorToCommentIndex[floor] = index
            }
        }

        var parentIndexByCommentIndex: [Int: Int] = [:]
        var parentFloorByCommentIndex: [Int: Int] = [:]
        var childrenByParentIndex: [Int: [Int]] = [:]
        var rootIndices: [Int] = []

        for (index, comment) in comments.enumerated() {
            guard !comment.isHot,
                  let floor = floorNumbers[index],
                  floor > 0 else {
                rootIndices.append(index)
                continue
            }

            let targets = resolveTargets(
                comment: comment,
                postID: postID,
                currentFloor: floor,
                baseURL: baseURL
            )

            var chosenParentIndex: Int?
            var chosenParentFloor: Int?
            for targetFloor in targets where targetFloor > 0 && targetFloor < floor {
                if let candidateIndex = floorToCommentIndex[targetFloor],
                   candidateIndex != index,
                   !wouldCreateCycle(child: index, parent: candidateIndex, parents: parentIndexByCommentIndex) {
                    chosenParentIndex = candidateIndex
                    chosenParentFloor = targetFloor
                    break
                }
            }

            if let parentIndex = chosenParentIndex, let parentFloor = chosenParentFloor {
                parentIndexByCommentIndex[index] = parentIndex
                parentFloorByCommentIndex[index] = parentFloor
                childrenByParentIndex[parentIndex, default: []].append(index)
            } else {
                rootIndices.append(index)
            }
        }

        var orderedNodes: [CommentTreeNode] = []
        orderedNodes.reserveCapacity(comments.count)
        var byIndex: [Int: CommentTreeNode] = [:]
        byIndex.reserveCapacity(comments.count)

        func visit(
            commentIndex: Int,
            depth: Int,
            ancestorContinuations: [Bool],
            isLastSibling: Bool
        ) {
            let comment = comments[commentIndex]
            let floor = floorNumbers[commentIndex]
            let parentFloor = parentFloorByCommentIndex[commentIndex]
            let visualDepth = min(depth, CommentTreeNode.maxVisualDepth)
            let children = childrenByParentIndex[commentIndex] ?? []

            let resolvedMarkdown: String?
            let rawVisibleMarkdown = visibleMarkdown(for: comment)
            if let rawMarkdown = rawVisibleMarkdown, !rawMarkdown.isEmpty,
               let parentFloor, let floor {
                resolvedMarkdown = CommentReplyRelationParser.displayMarkdown(
                    from: rawMarkdown,
                    parentFloor: parentFloor,
                    postID: postID,
                    currentFloor: floor,
                    baseURL: baseURL
                )
            } else {
                resolvedMarkdown = rawVisibleMarkdown
            }

            let node = CommentTreeNode(
                commentIndex: commentIndex,
                floor: floor,
                parentFloor: parentFloor,
                depth: depth,
                visualDepth: visualDepth,
                ancestorContinuations: ancestorContinuations,
                isLastSibling: isLastSibling,
                hasChildren: !children.isEmpty,
                displayMarkdown: resolvedMarkdown
            )
            orderedNodes.append(node)
            byIndex[commentIndex] = node

            let childDepth = depth + 1
            let nextContinuations = depth == 0 ? [] : (ancestorContinuations + [!isLastSibling])

            for (childOffset, childIndex) in children.enumerated() {
                let childIsLast = childOffset == children.count - 1
                visit(
                    commentIndex: childIndex,
                    depth: childDepth,
                    ancestorContinuations: nextContinuations,
                    isLastSibling: childIsLast
                )
            }
        }

        for (offset, rootIndex) in rootIndices.enumerated() {
            let isLastRoot = offset == rootIndices.count - 1
            visit(
                commentIndex: rootIndex,
                depth: 0,
                ancestorContinuations: [],
                isLastSibling: isLastRoot
            )
        }

        return CommentTreeLayout(nodes: orderedNodes, nodesByCommentIndex: byIndex)
    }

    private static func wouldCreateCycle(
        child: Int,
        parent: Int,
        parents: [Int: Int]
    ) -> Bool {
        var cursor: Int? = parent
        var visited = Set<Int>([child])
        while let current = cursor {
            if !visited.insert(current).inserted {
                return true
            }
            cursor = parents[current]
        }
        return false
    }

    private static func visibleMarkdown(for comment: Comment) -> String? {
        comment.hasVisibleMarkdown ? comment.markdown : nil
    }

    private static func resolveTargets(
        comment: Comment,
        postID: String,
        currentFloor: Int,
        baseURL: URL
    ) -> [Int] {
        let markdownTargets = CommentReplyRelationParser.extractTargets(
            from: visibleMarkdown(for: comment),
            postID: postID,
            currentFloor: currentFloor,
            baseURL: baseURL
        )
        if !markdownTargets.isEmpty {
            return markdownTargets
        }
        return extractTargetsFromHTML(comment.contentHTML, postID: postID, currentFloor: currentFloor)
    }

    private static func extractTargetsFromHTML(
        _ html: String,
        postID: String,
        currentFloor: Int
    ) -> [Int] {
        guard !html.isEmpty, currentFloor > 0 else { return [] }
        let escapedPostID = NSRegularExpression.escapedPattern(for: postID)
        let pattern = #"href=["'][^"']*post-\#(escapedPostID)-\d+#(\d+)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        var results: [Int] = []
        var seen = Set<Int>()
        for match in matches {
            guard match.numberOfRanges > 1 else { continue }
            let digits = nsHTML.substring(with: match.range(at: 1))
            if let floor = Int(digits), floor > 0, floor < currentFloor, seen.insert(floor).inserted {
                results.append(floor)
            }
        }
        return results
    }
}
