//
//  TemplateService.swift
//  test_yoga_ios
//

import Foundation
import FirebaseFirestore

/// Reads YogaGeek's templates, which anyone can read (no sign-in needed), and saves an admin's changes to them
class TemplateService {
    private let db = Firestore.firestore()
    private let collectionName = "sequence_templates"

    func fetchTemplates() async throws -> [SequenceTemplate] {
        let snapshot = try await db.collection(collectionName).order(by: "order").getDocuments()

        return snapshot.documents.compactMap { document -> SequenceTemplate? in
            let data = document.data()
            // A deleted template is hidden rather than removed, so seed_templates.py can tell
            guard data["hidden"] as? Bool != true,
                  let name = data["name"] as? String,
                  let sectionsData = data["sections"] as? [[String: Any]] else { return nil }

            let sections = sectionsData.compactMap { section -> SequenceTemplate.Section? in
                let poses = (section["poses"] as? [Any] ?? []).compactMap { pose -> PoseEntry? in
                    // seed_templates.py keeps only the pose's id, as templates did before they could be changed pose by pose
                    if let poseId = pose as? String { return PoseEntry(poseId: poseId) }
                    return (pose as? [String: Any]).flatMap(SequenceService.parsePoseEntry)
                }
                guard !poses.isEmpty else { return nil }
                return SequenceTemplate.Section(
                    name: section["name"] as? String ?? "",
                    seconds: section["seconds"] as? Int ?? 0,
                    poses: poses,
                    sectionDuration: section["sectionDuration"] as? Int,
                    repetitions: PoseEntry.repetitions(section["repetitions"] as? Int),
                    switchSides: section["switchSides"] as? Bool == true
                )
            }
            guard !sections.isEmpty else { return nil }

            return SequenceTemplate(
                id: document.documentID,
                name: name,
                description: data["description"] as? String ?? "",
                goal: data["goal"] as? String ?? "",
                minutes: data["minutes"] as? Int ?? 0,
                level: data["level"] as? String ?? "",
                sections: sections,
                order: data["order"] as? Int ?? 0,
                published: data["published"] as? Bool == true
            )
        }
    }

    /// Saves a new or changed template for everyone; marked as changed in the app, so seed_templates.py leaves it be
    func save(_ template: SequenceTemplate, userId: String) async throws {
        try await db.collection(collectionName).document(template.id).setData([
            "name": template.name,
            "description": template.description,
            "goal": template.goal,
            "minutes": template.minutes,
            "level": template.level,
            "order": template.order,
            "published": template.published,
            "sections": template.sections.map { section in
                var data: [String: Any] = [
                    "name": section.name,
                    "seconds": section.seconds,
                    "poses": section.poses.map(SequenceService.encodePoseEntry)
                ]
                if let sectionDuration = section.sectionDuration {
                    data["sectionDuration"] = sectionDuration
                }
                if let repetitions = section.repetitions {
                    data["repetitions"] = repetitions
                }
                if section.switchSides {
                    data["switchSides"] = true
                }
                return data
            },
            "editedInApp": true,
            "updatedBy": userId,
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }

    /// Takes the template out of the Templates tab for everyone
    func delete(_ template: SequenceTemplate, userId: String) async throws {
        try await db.collection(collectionName).document(template.id).updateData([
            "hidden": true,
            "updatedBy": userId,
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }
}
