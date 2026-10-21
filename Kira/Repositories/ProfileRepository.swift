//
//  ProfileRepository.swift
//  Kira
//
//  Created by Karyna Budi Sanjaya on 20/10/26.
//

import Supabase

class ProfileRepository {
  func insertProfile(_ profile: Profile) async throws {
    try await supabase
      .from("profiles")
      .insert(profile)
      .execute()
  }

//  func getProfile(userId: String) async throws -> Profile {
//    try await supabase
//      .from("profiles")
//      .select()
//      .eq("user_id", value: userId)
//      .single()
//      .execute()
//      .value
//  }

  func updateProfile(_ profile: Profile) async throws {
    try await supabase
      .from("profiles")
      .update(profile)
      .eq("user_id", value: profile.user_id)
      .execute()
  }

  func deleteProfile(userId: String) async throws {
    try await supabase
      .from("profiles")
      .delete()
      .eq("user_id", value: userId)
      .execute()
  }
}
