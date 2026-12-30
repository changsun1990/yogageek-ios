//
//  PoseService.swift
//  test_yoga_ios
//
//  Created by Chang Liu on 1/13/26.
//

import Foundation
import FirebaseFirestore

class PoseService {
    private let db = Firestore.firestore()
    private let collectionName = "new_poses"

    func fetchPoses() async throws -> [Pose] {
        let snapshot = try await db.collection(collectionName).getDocuments()

        let poses = snapshot.documents.compactMap { document -> Pose? in
            let data = document.data()

            guard let nameEnglish = data["nameEnglish"] as? String else { return nil }

            let nameSanskrit = data["nameSunskrit"] as? String ?? ""
            let pronunciation = data["pronunciation"] as? String ?? ""
            let pronunciationAudioURL = data["pronunciationAudioURL"] as? String ?? ""
            let description = data["description"] as? String ?? ""
            let benefit = data["benefit"] as? String ?? ""
            // Stored as a list of muscles, or as text in older poses
            let muscleGroup = (data["muscleGroup"] as? [String])?.joined(separator: ", ") ?? data["muscleGroup"] as? String ?? ""
            let categories = data["category"] as? [String] ?? ["Standing"]
            let difficultyString = data["difficulty"] as? String ?? "beginner"
            let sampleCues = data["sampleCues"] as? [String] ?? []
            let variations = data["variations"] as? [String] ?? []

            let mechanics: PoseMechanics
            if let mechanicsData = data["mechanics"] as? [String: Any] {
                mechanics = PoseMechanics(
                    alignmentPrinciple: mechanicsData["alignment_principle"] as? String ?? "",
                    commonCorrection: mechanicsData["common_correction"] as? String ?? "",
                    keyEngagement: mechanicsData["key_engagement"] as? String ?? ""
                )
            } else {
                mechanics = .empty
            }

            var imageURL = data["imageURL"] as? String ?? "figure.yoga"

            // Handle different Firebase Storage URL formats
            let storagePrefix = "https://storage.googleapis.com/"
            let gsPrefix = "gs://"

            if imageURL.hasPrefix(storagePrefix),
               let slashIndex = imageURL.dropFirst(storagePrefix.count).firstIndex(of: "/") {
                // Format: https://storage.googleapis.com/bucket/path/image.jpg
                let remainder = imageURL.dropFirst(storagePrefix.count)
                let bucket = String(remainder[..<slashIndex])
                // Some stored links are already percent-encoded ("%28" for "("), so decode first to avoid encoding twice
                let rawPath = String(remainder[remainder.index(after: slashIndex)...])
                let path = rawPath.removingPercentEncoding ?? rawPath
                let encodedPath = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)?
                    .replacingOccurrences(of: "/", with: "%2F") ?? path
                imageURL = "https://firebasestorage.googleapis.com/v0/b/\(bucket)/o/\(encodedPath)?alt=media"
            } else if imageURL.hasPrefix(gsPrefix),
                      let slashIndex = imageURL.dropFirst(gsPrefix.count).firstIndex(of: "/") {
                // Format: gs://bucket/path/image.jpg
                let remainder = imageURL.dropFirst(gsPrefix.count)
                let bucket = String(remainder[..<slashIndex])
                // Some stored links are already percent-encoded ("%28" for "("), so decode first to avoid encoding twice
                let rawPath = String(remainder[remainder.index(after: slashIndex)...])
                let path = rawPath.removingPercentEncoding ?? rawPath
                let encodedPath = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)?
                    .replacingOccurrences(of: "/", with: "%2F") ?? path
                imageURL = "https://firebasestorage.googleapis.com/v0/b/\(bucket)/o/\(encodedPath)?alt=media"
            }
            // If it's already a firebasestorage.googleapis.com URL or a regular URL, use as-is

            let difficulty = PoseDifficulty(rawValue: difficultyString) ?? .beginner

            return Pose(
                id: document.documentID,
                nameEnglish: nameEnglish,
                nameSanskrit: nameSanskrit,
                pronunciation: pronunciation,
                pronunciationAudioURL: pronunciationAudioURL,
                description: description,
                benefit: benefit,
                sampleCues: sampleCues,
                mechanics: mechanics,
                muscleGroup: muscleGroup,
                variations: variations,
                imageURL: imageURL,
                categories: categories,
                difficulty: difficulty,
                oneSided: data["oneSided"] as? Bool == true
            )
        }

        return poses
    }

    func addPose(_ pose: Pose) async throws {
        let data: [String: Any] = [
            "nameEnglish": pose.nameEnglish,
            "nameSunskrit": pose.nameSanskrit,
            "pronunciation": pose.pronunciation,
            "pronunciationAudioURL": pose.pronunciationAudioURL,
            "description": pose.description,
            "benefit": pose.benefit,
            "sampleCues": pose.sampleCues,
            "mechanics": pose.mechanics,
            "muscleGroup": pose.muscleGroup,
            "variations": pose.variations,
            "imageURL": pose.imageURL,
            "category": pose.categories,
            "difficulty": pose.difficulty.rawValue
        ]

        try await db.collection(collectionName).document(pose.id).setData(data)
    }
}
