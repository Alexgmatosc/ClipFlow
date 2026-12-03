import Foundation
import SwiftData

enum ClipFlowSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [ClipboardItem.self]
    }
}

enum ClipFlowMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [ClipFlowSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}
