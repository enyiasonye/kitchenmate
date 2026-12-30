import Foundation
import Supabase

internal enum PublicSchema {
  internal enum MemberRole: String, Codable, Hashable, Sendable {
    case owner = "owner"
    case assistant = "assistant"
  }
  internal enum PushState: String, Codable, Hashable, Sendable {
    case pending = "pending"
    case sent = "sent"
    case failed = "failed"
  }
  internal enum RunStatus: String, Codable, Hashable, Sendable {
    case running = "running"
    case succeeded = "succeeded"
    case failed = "failed"
  }
  internal enum SourceKind: String, Codable, Hashable, Sendable {
    case recipe = "recipe"
    case reminder = "reminder"
    case cookidoo = "cookidoo"
    case assistant = "assistant"
    case manual = "manual"
  }
  internal struct AliasesSelect: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let itemId: UUID
    internal let phrase: String
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case itemId = "item_id"
      case phrase = "phrase"
      case updatedAt = "updated_at"
    }
  }
  internal struct AliasesInsert: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let itemId: UUID
    internal let phrase: String
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case itemId = "item_id"
      case phrase = "phrase"
      case updatedAt = "updated_at"
    }
  }
  internal struct AliasesUpdate: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let itemId: UUID?
    internal let phrase: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case itemId = "item_id"
      case phrase = "phrase"
      case updatedAt = "updated_at"
    }
  }
  internal struct DeviceTokensSelect: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let environment: String
    internal let householdId: UUID
    internal let id: UUID
    internal let token: String
    internal let updatedAt: String
    internal let userId: UUID
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case environment = "environment"
      case householdId = "household_id"
      case id = "id"
      case token = "token"
      case updatedAt = "updated_at"
      case userId = "user_id"
    }
  }
  internal struct DeviceTokensInsert: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let environment: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let token: String
    internal let updatedAt: String?
    internal let userId: UUID
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case environment = "environment"
      case householdId = "household_id"
      case id = "id"
      case token = "token"
      case updatedAt = "updated_at"
      case userId = "user_id"
    }
  }
  internal struct DeviceTokensUpdate: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let environment: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let token: String?
    internal let updatedAt: String?
    internal let userId: UUID?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case environment = "environment"
      case householdId = "household_id"
      case id = "id"
      case token = "token"
      case updatedAt = "updated_at"
      case userId = "user_id"
    }
  }
  internal struct GroceryEntriesSelect: Codable, Hashable, Sendable {
    internal let buyCount: Int32
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let itemId: UUID?
    internal let oneTimeProductId: UUID?
    internal let pushState: PushState
    internal let quantityLastSent: Int32?
    internal let ticked: Bool
    internal let unavailable: Bool
    internal let unresolvedText: String?
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case buyCount = "buy_count"
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case itemId = "item_id"
      case oneTimeProductId = "one_time_product_id"
      case pushState = "push_state"
      case quantityLastSent = "quantity_last_sent"
      case ticked = "ticked"
      case unavailable = "unavailable"
      case unresolvedText = "unresolved_text"
      case updatedAt = "updated_at"
    }
  }
  internal struct GroceryEntriesInsert: Codable, Hashable, Sendable {
    internal let buyCount: Int32?
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let itemId: UUID?
    internal let oneTimeProductId: UUID?
    internal let pushState: PushState?
    internal let quantityLastSent: Int32?
    internal let ticked: Bool?
    internal let unavailable: Bool?
    internal let unresolvedText: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case buyCount = "buy_count"
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case itemId = "item_id"
      case oneTimeProductId = "one_time_product_id"
      case pushState = "push_state"
      case quantityLastSent = "quantity_last_sent"
      case ticked = "ticked"
      case unavailable = "unavailable"
      case unresolvedText = "unresolved_text"
      case updatedAt = "updated_at"
    }
  }
  internal struct GroceryEntriesUpdate: Codable, Hashable, Sendable {
    internal let buyCount: Int32?
    internal let deletedAt: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let itemId: UUID?
    internal let oneTimeProductId: UUID?
    internal let pushState: PushState?
    internal let quantityLastSent: Int32?
    internal let ticked: Bool?
    internal let unavailable: Bool?
    internal let unresolvedText: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case buyCount = "buy_count"
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case itemId = "item_id"
      case oneTimeProductId = "one_time_product_id"
      case pushState = "push_state"
      case quantityLastSent = "quantity_last_sent"
      case ticked = "ticked"
      case unavailable = "unavailable"
      case unresolvedText = "unresolved_text"
      case updatedAt = "updated_at"
    }
  }
  internal struct GroceryEntrySourcesSelect: Codable, Hashable, Sendable {
    internal let amountText: String?
    internal let deletedAt: String?
    internal let entryId: UUID
    internal let externalRef: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let kind: SourceKind
    internal let label: String?
    internal let recipeId: UUID?
    internal let recipeRemoved: Bool
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case amountText = "amount_text"
      case deletedAt = "deleted_at"
      case entryId = "entry_id"
      case externalRef = "external_ref"
      case householdId = "household_id"
      case id = "id"
      case kind = "kind"
      case label = "label"
      case recipeId = "recipe_id"
      case recipeRemoved = "recipe_removed"
      case updatedAt = "updated_at"
    }
  }
  internal struct GroceryEntrySourcesInsert: Codable, Hashable, Sendable {
    internal let amountText: String?
    internal let deletedAt: String?
    internal let entryId: UUID
    internal let externalRef: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let kind: SourceKind
    internal let label: String?
    internal let recipeId: UUID?
    internal let recipeRemoved: Bool?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case amountText = "amount_text"
      case deletedAt = "deleted_at"
      case entryId = "entry_id"
      case externalRef = "external_ref"
      case householdId = "household_id"
      case id = "id"
      case kind = "kind"
      case label = "label"
      case recipeId = "recipe_id"
      case recipeRemoved = "recipe_removed"
      case updatedAt = "updated_at"
    }
  }
  internal struct GroceryEntrySourcesUpdate: Codable, Hashable, Sendable {
    internal let amountText: String?
    internal let deletedAt: String?
    internal let entryId: UUID?
    internal let externalRef: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let kind: SourceKind?
    internal let label: String?
    internal let recipeId: UUID?
    internal let recipeRemoved: Bool?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case amountText = "amount_text"
      case deletedAt = "deleted_at"
      case entryId = "entry_id"
      case externalRef = "external_ref"
      case householdId = "household_id"
      case id = "id"
      case kind = "kind"
      case label = "label"
      case recipeId = "recipe_id"
      case recipeRemoved = "recipe_removed"
      case updatedAt = "updated_at"
    }
  }
  internal struct HouseholdMembersSelect: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let role: MemberRole
    internal let updatedAt: String
    internal let userId: UUID
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case role = "role"
      case updatedAt = "updated_at"
      case userId = "user_id"
    }
  }
  internal struct HouseholdMembersInsert: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let role: MemberRole
    internal let updatedAt: String?
    internal let userId: UUID
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case role = "role"
      case updatedAt = "updated_at"
      case userId = "user_id"
    }
  }
  internal struct HouseholdMembersUpdate: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let role: MemberRole?
    internal let updatedAt: String?
    internal let userId: UUID?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case role = "role"
      case updatedAt = "updated_at"
      case userId = "user_id"
    }
  }
  internal struct HouseholdsSelect: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let id: UUID
    internal let name: String
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case id = "id"
      case name = "name"
      case updatedAt = "updated_at"
    }
  }
  internal struct HouseholdsInsert: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let id: UUID?
    internal let name: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case id = "id"
      case name = "name"
      case updatedAt = "updated_at"
    }
  }
  internal struct HouseholdsUpdate: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let id: UUID?
    internal let name: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case id = "id"
      case name = "name"
      case updatedAt = "updated_at"
    }
  }
  internal struct ItemsSelect: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let lastProductName: String?
    internal let name: String
    internal let productId: UUID?
    internal let updatedAt: String
    internal let usuallyHave: Bool
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case lastProductName = "last_product_name"
      case name = "name"
      case productId = "product_id"
      case updatedAt = "updated_at"
      case usuallyHave = "usually_have"
    }
  }
  internal struct ItemsInsert: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let lastProductName: String?
    internal let name: String
    internal let productId: UUID?
    internal let updatedAt: String?
    internal let usuallyHave: Bool?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case lastProductName = "last_product_name"
      case name = "name"
      case productId = "product_id"
      case updatedAt = "updated_at"
      case usuallyHave = "usually_have"
    }
  }
  internal struct ItemsUpdate: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let lastProductName: String?
    internal let name: String?
    internal let productId: UUID?
    internal let updatedAt: String?
    internal let usuallyHave: Bool?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case lastProductName = "last_product_name"
      case name = "name"
      case productId = "product_id"
      case updatedAt = "updated_at"
      case usuallyHave = "usually_have"
    }
  }
  internal struct ProductsSelect: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let externalId: String
    internal let householdId: UUID
    internal let id: UUID
    internal let imageUrl: String?
    internal let link: String?
    internal let name: String
    internal let size: String?
    internal let storeId: String
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case externalId = "external_id"
      case householdId = "household_id"
      case id = "id"
      case imageUrl = "image_url"
      case link = "link"
      case name = "name"
      case size = "size"
      case storeId = "store_id"
      case updatedAt = "updated_at"
    }
  }
  internal struct ProductsInsert: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let externalId: String
    internal let householdId: UUID
    internal let id: UUID?
    internal let imageUrl: String?
    internal let link: String?
    internal let name: String
    internal let size: String?
    internal let storeId: String
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case externalId = "external_id"
      case householdId = "household_id"
      case id = "id"
      case imageUrl = "image_url"
      case link = "link"
      case name = "name"
      case size = "size"
      case storeId = "store_id"
      case updatedAt = "updated_at"
    }
  }
  internal struct ProductsUpdate: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let externalId: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let imageUrl: String?
    internal let link: String?
    internal let name: String?
    internal let size: String?
    internal let storeId: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case externalId = "external_id"
      case householdId = "household_id"
      case id = "id"
      case imageUrl = "image_url"
      case link = "link"
      case name = "name"
      case size = "size"
      case storeId = "store_id"
      case updatedAt = "updated_at"
    }
  }
  internal struct SettingsSelect: Codable, Hashable, Sendable {
    internal let dailySyncTime: String
    internal let defaultStoreId: String?
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let notifyGroceries: Bool
    internal let notifyPicks: Bool
    internal let syncedListName: String?
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case dailySyncTime = "daily_sync_time"
      case defaultStoreId = "default_store_id"
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case notifyGroceries = "notify_groceries"
      case notifyPicks = "notify_picks"
      case syncedListName = "synced_list_name"
      case updatedAt = "updated_at"
    }
  }
  internal struct SettingsInsert: Codable, Hashable, Sendable {
    internal let dailySyncTime: String?
    internal let defaultStoreId: String?
    internal let deletedAt: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let notifyGroceries: Bool?
    internal let notifyPicks: Bool?
    internal let syncedListName: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case dailySyncTime = "daily_sync_time"
      case defaultStoreId = "default_store_id"
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case notifyGroceries = "notify_groceries"
      case notifyPicks = "notify_picks"
      case syncedListName = "synced_list_name"
      case updatedAt = "updated_at"
    }
  }
  internal struct SettingsUpdate: Codable, Hashable, Sendable {
    internal let dailySyncTime: String?
    internal let defaultStoreId: String?
    internal let deletedAt: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let notifyGroceries: Bool?
    internal let notifyPicks: Bool?
    internal let syncedListName: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case dailySyncTime = "daily_sync_time"
      case defaultStoreId = "default_store_id"
      case deletedAt = "deleted_at"
      case householdId = "household_id"
      case id = "id"
      case notifyGroceries = "notify_groceries"
      case notifyPicks = "notify_picks"
      case syncedListName = "synced_list_name"
      case updatedAt = "updated_at"
    }
  }
  internal struct StoreCredentialsSelect: Codable, Hashable, Sendable {
    internal let chainStartedAt: String?
    internal let credential: String
    internal let deadAt: String?
    internal let deletedAt: String?
    internal let expiresAt: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let lastRefreshedAt: String?
    internal let nextRefreshAt: String?
    internal let refreshLockId: UUID?
    internal let refreshLockedUntil: String?
    internal let refreshStep: Int32
    internal let storeId: String
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case chainStartedAt = "chain_started_at"
      case credential = "credential"
      case deadAt = "dead_at"
      case deletedAt = "deleted_at"
      case expiresAt = "expires_at"
      case householdId = "household_id"
      case id = "id"
      case lastRefreshedAt = "last_refreshed_at"
      case nextRefreshAt = "next_refresh_at"
      case refreshLockId = "refresh_lock_id"
      case refreshLockedUntil = "refresh_locked_until"
      case refreshStep = "refresh_step"
      case storeId = "store_id"
      case updatedAt = "updated_at"
    }
  }
  internal struct StoreCredentialsInsert: Codable, Hashable, Sendable {
    internal let chainStartedAt: String?
    internal let credential: String
    internal let deadAt: String?
    internal let deletedAt: String?
    internal let expiresAt: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let lastRefreshedAt: String?
    internal let nextRefreshAt: String?
    internal let refreshLockId: UUID?
    internal let refreshLockedUntil: String?
    internal let refreshStep: Int32?
    internal let storeId: String
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case chainStartedAt = "chain_started_at"
      case credential = "credential"
      case deadAt = "dead_at"
      case deletedAt = "deleted_at"
      case expiresAt = "expires_at"
      case householdId = "household_id"
      case id = "id"
      case lastRefreshedAt = "last_refreshed_at"
      case nextRefreshAt = "next_refresh_at"
      case refreshLockId = "refresh_lock_id"
      case refreshLockedUntil = "refresh_locked_until"
      case refreshStep = "refresh_step"
      case storeId = "store_id"
      case updatedAt = "updated_at"
    }
  }
  internal struct StoreCredentialsUpdate: Codable, Hashable, Sendable {
    internal let chainStartedAt: String?
    internal let credential: String?
    internal let deadAt: String?
    internal let deletedAt: String?
    internal let expiresAt: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let lastRefreshedAt: String?
    internal let nextRefreshAt: String?
    internal let refreshLockId: UUID?
    internal let refreshLockedUntil: String?
    internal let refreshStep: Int32?
    internal let storeId: String?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case chainStartedAt = "chain_started_at"
      case credential = "credential"
      case deadAt = "dead_at"
      case deletedAt = "deleted_at"
      case expiresAt = "expires_at"
      case householdId = "household_id"
      case id = "id"
      case lastRefreshedAt = "last_refreshed_at"
      case nextRefreshAt = "next_refresh_at"
      case refreshLockId = "refresh_lock_id"
      case refreshLockedUntil = "refresh_locked_until"
      case refreshStep = "refresh_step"
      case storeId = "store_id"
      case updatedAt = "updated_at"
    }
  }
  internal struct StoreRefreshLogSelect: Codable, Hashable, Sendable {
    internal let attemptedAt: String
    internal let chainAge: String?
    internal let error: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let idleGap: String?
    internal let ok: Bool
    internal let storeId: String
    internal enum CodingKeys: String, CodingKey {
      case attemptedAt = "attempted_at"
      case chainAge = "chain_age"
      case error = "error"
      case householdId = "household_id"
      case id = "id"
      case idleGap = "idle_gap"
      case ok = "ok"
      case storeId = "store_id"
    }
  }
  internal struct StoreRefreshLogInsert: Codable, Hashable, Sendable {
    internal let attemptedAt: String?
    internal let chainAge: String?
    internal let error: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let idleGap: String?
    internal let ok: Bool
    internal let storeId: String
    internal enum CodingKeys: String, CodingKey {
      case attemptedAt = "attempted_at"
      case chainAge = "chain_age"
      case error = "error"
      case householdId = "household_id"
      case id = "id"
      case idleGap = "idle_gap"
      case ok = "ok"
      case storeId = "store_id"
    }
  }
  internal struct StoreRefreshLogUpdate: Codable, Hashable, Sendable {
    internal let attemptedAt: String?
    internal let chainAge: String?
    internal let error: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let idleGap: String?
    internal let ok: Bool?
    internal let storeId: String?
    internal enum CodingKeys: String, CodingKey {
      case attemptedAt = "attempted_at"
      case chainAge = "chain_age"
      case error = "error"
      case householdId = "household_id"
      case id = "id"
      case idleGap = "idle_gap"
      case ok = "ok"
      case storeId = "store_id"
    }
  }
  internal struct SyncedListRunsSelect: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let error: String?
    internal let finishedAt: String?
    internal let householdId: UUID
    internal let id: UUID
    internal let merged: Int32
    internal let startedAt: String
    internal let startedBy: UUID?
    internal let status: RunStatus
    internal let taken: Int32
    internal let unresolved: Int32
    internal let updatedAt: String
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case error = "error"
      case finishedAt = "finished_at"
      case householdId = "household_id"
      case id = "id"
      case merged = "merged"
      case startedAt = "started_at"
      case startedBy = "started_by"
      case status = "status"
      case taken = "taken"
      case unresolved = "unresolved"
      case updatedAt = "updated_at"
    }
  }
  internal struct SyncedListRunsInsert: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let error: String?
    internal let finishedAt: String?
    internal let householdId: UUID
    internal let id: UUID?
    internal let merged: Int32?
    internal let startedAt: String?
    internal let startedBy: UUID?
    internal let status: RunStatus?
    internal let taken: Int32?
    internal let unresolved: Int32?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case error = "error"
      case finishedAt = "finished_at"
      case householdId = "household_id"
      case id = "id"
      case merged = "merged"
      case startedAt = "started_at"
      case startedBy = "started_by"
      case status = "status"
      case taken = "taken"
      case unresolved = "unresolved"
      case updatedAt = "updated_at"
    }
  }
  internal struct SyncedListRunsUpdate: Codable, Hashable, Sendable {
    internal let deletedAt: String?
    internal let error: String?
    internal let finishedAt: String?
    internal let householdId: UUID?
    internal let id: UUID?
    internal let merged: Int32?
    internal let startedAt: String?
    internal let startedBy: UUID?
    internal let status: RunStatus?
    internal let taken: Int32?
    internal let unresolved: Int32?
    internal let updatedAt: String?
    internal enum CodingKeys: String, CodingKey {
      case deletedAt = "deleted_at"
      case error = "error"
      case finishedAt = "finished_at"
      case householdId = "household_id"
      case id = "id"
      case merged = "merged"
      case startedAt = "started_at"
      case startedBy = "started_by"
      case status = "status"
      case taken = "taken"
      case unresolved = "unresolved"
      case updatedAt = "updated_at"
    }
  }
}
