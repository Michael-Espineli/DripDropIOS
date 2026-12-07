//
//  TaskGroupCardView.swift
//  DripDrop
//
//  Created by Michael Espineli on 12/8/24.
//

import SwiftUI

struct TaskGroupCardView: View {
    let taskGroup: JobTaskGroup

    var body: some View {
        WorkspaceSettingsRow(
            title: taskGroup.name,
            systemImage: "checklist",
            subtitle: taskGroup.description,
            accessory: taskGroup.numberOfTasks == 1 ? "1 task" : "\(taskGroup.numberOfTasks) tasks",
            tone: .cyan
        )
    }
}
