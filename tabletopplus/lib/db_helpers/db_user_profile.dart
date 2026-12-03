// -----------------------------------------------------------------------
// Filename: db_user_profile.dart
// Original Author: Dan Grissom
// Creation Date: 5/22/2024
// Copyright: (c) 2024 CSC322
// Description: This file contains the database helper functions for user
//              profiles.

////////////////////////////////////////////////////////////////////////////////////////////
// Imports
////////////////////////////////////////////////////////////////////////////////////////////
// Dart imports

// Flutter external package imports
import 'package:firebase_core/firebase_core.dart';
import 'package:image/image.dart' as img;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/cupertino.dart';

// App relative file imports
import '../providers/provider_user_profile.dart';
import '../util/logging/app_logger.dart';
import '../models/user_profile.dart';
import 'firestore_keys.dart';

////////////////////////////////////////////////////////////////////////////////////////////
// Class definition for DB Helper
////////////////////////////////////////////////////////////////////////////////////////////
class DBUserProfile {
  // Static variables

  ////////////////////////////////////////////////////////////////////////////////////////////
  // Legacy helper API retained for callers; streams are now owned by Riverpod.
  ////////////////////////////////////////////////////////////////////////////////////////////
  static Future<void> cancelProfileUpdateStream() async {}

  static Future<bool> fetchUserProfileAndSyncProvider(ProviderUserProfile providerUserProfile) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    try {
      final doc = await FirebaseFirestore.instance.collection(FS_COL_IC_USER_PROFILES).doc(user.uid).get();
      if (!doc.exists || doc.data() == null) return false;
      final data = Map<String, dynamic>.from(doc.data()!);
      data['email'] = user.email ?? '';
      await providerUserProfile.updateUserProfile(UserProfile.defFromJsonDbObject(data, user.uid));
      return providerUserProfile.dataLoaded;
    } catch (e) {
      AppLogger.error('Encountered problem loading user profile from firestore: $e');
      return false;
    }
  }

  ////////////////////////////////////////////////////////////////////////////////////////////
  // Writes the provided user profile to the database
  ////////////////////////////////////////////////////////////////////////////////////////////
  static Future<bool> writeUserProfile(UserProfile userProfile, {merge = true}) async {
    // Initialize success variable
    bool success = false;

    // Get Firebase instance
    var db = FirebaseFirestore.instance;
    if (FirebaseAuth.instance.currentUser != null) {
      // Get the authenticated firebase user
      final FirebaseAuth auth = FirebaseAuth.instance;
      final User? user = auth.currentUser;

      // If no user logged in, return; otherwise continue
      if (user == null) {
        return false;
      }
      String uid = user.uid;

      // Try to get the user's data from firestore
      try {
        // Attempt to write data
        await db.collection(FS_COL_IC_USER_PROFILES).doc(uid).set(userProfile.toJsonForDb(), SetOptions(merge: merge));
        success = true;
      } catch (e) {
        AppLogger.error("Encountered problem writing user profile to firestore.$e");

        success = false;
      }
    }

    // Return status
    return success;
  }

  ////////////////////////////////////////////////////////////////////////////////////////////
  // Writes the dark mode preference for the specified user to the database
  ////////////////////////////////////////////////////////////////////////////////////////////
  static Future<bool> writeDarkModePreference(String uid, bool isDarkMode) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid) return false;

    try {
      await FirebaseFirestore.instance.collection(FS_COL_IC_USER_PROFILES).doc(uid).set({
        FS_KEY_DARK_MODE: isDarkMode,
      }, SetOptions(merge: true));
      return true;
    } catch (e) {
      AppLogger.error('Encountered problem writing dark mode preference to Firestore: $e');
      return false;
    }
  }

  // Profile photos are stored separately from the main profile document.
  // This avoids Firebase Storage billing and prevents every profile snapshot
  // from downloading image bytes.
  static DocumentReference<Map<String, dynamic>> _avatarDoc(String uid) =>
      FirebaseFirestore.instance
          .collection(FS_COL_IC_USER_PROFILES)
          .doc(uid)
          .collection('assets')
          .doc('avatar');

  static Future<bool> fetchUserProfileImageAndSyncProvider(
      ProviderUserProfile providerUserProfile) async {
    final image = await fetchUserProfileImageFromUid(
      providerUserProfile.uid, true,
    );
    providerUserProfile.userImage = image;
    return image != null;
  }

  /// Avatars are intentionally private to the signed-in account.
  static Future<ImageProvider?> fetchUserProfileImageFromUid(
      String uid, bool attemptFetch) async {
    if (!attemptFetch || uid.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      return null;
    }
    try {
      final snapshot = await _avatarDoc(uid).get();
      final data = snapshot.data();
      final bytes = data?['bytes'];
      if (bytes is Blob && bytes.bytes.isNotEmpty) {
        return MemoryImage(bytes.bytes);
      }
    } catch (error) {
      AppLogger.error('Unable to fetch Firestore profile picture: $error');
    }
    return null;
  }

  /// Compress avatars to a small JPEG before storing them in Firestore.
  /// Limits are intentionally much lower than Firestore's 1 MiB document cap.
  static Future<bool> uploadNewUserProfileImage(
      Uint8List bytes, String uid) async {
    if (FirebaseAuth.instance.currentUser?.uid != uid ||
        bytes.lengthInBytes < 4 ||
        bytes.lengthInBytes > 8 * 1024 * 1024) {
      return false;
    }
    final isPng = bytes.length >= 8 &&
        bytes[0] == 0x89 && bytes[1] == 0x50 &&
        bytes[2] == 0x4E && bytes[3] == 0x47;
    final isJpeg = bytes.length >= 3 &&
        bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
    if (!isPng && !isJpeg) return false;

    try {
      final encoded = await compute(compressProfileAvatarForFirestore, bytes);
      await _avatarDoc(uid).set({
        'bytes': Blob(encoded),
        'mimeType': 'image/jpeg',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (error) {
      AppLogger.error('Unable to save Firestore profile picture: $error');
      return false;
    }
  }

  static Future<bool> deleteUserProfileImage(
      ProviderUserProfile providerUserProfile) async {
    final uid = providerUserProfile.uid;
    if (FirebaseAuth.instance.currentUser?.uid != uid || uid.isEmpty) {
      return false;
    }
    try {
      // Deleting a missing document is harmless.
      await _avatarDoc(uid).delete();
      return true;
    } catch (error) {
      AppLogger.error('Unable to delete Firestore profile picture: $error');
      return false;
    }
  }

  ////////////////////////////////////////////////////////////////////////////////
  // Deletes the account data associated with the current user.
  //
  // Returns: A Future that completes when the account data is successfully deleted.
  ////////////////////////////////////////////////////////////////////////////////
  static Future<void> deleteAccountData() async {
    try {
      User? currentUser = FirebaseAuth.instance.currentUser; // Retrieve the currently authenticated user
      if (currentUser == null) {
        return; // Exit the method if the user is null
      }
      String userID = currentUser.uid; // User ID
      await _avatarDoc(userID).delete();
      await FirebaseFirestore.instance
          .collection(FS_COL_IC_USER_PROFILES)
          .doc(userID)
          .delete(); // Delete the document associated with the user ID from the "FS_COL_MIC_USER_PROFILES" collection

      AppLogger.print('Document deleted successfully!');
    } catch (e) {
      AppLogger.error('Error deleting document: $e');
    }
  }
}


/// Called via compute() so resizing doesn't block the Flutter UI thread.
Uint8List compressProfileAvatarForFirestore(Uint8List original) {
  final decoded = img.decodeImage(original, frame: 0);
  if (decoded == null) {
    throw const FormatException('Unable to decode the profile picture.');
  }

  const maximumBytes = 128 * 1024;
  for (final dimension in [384, 256, 192, 128]) {
    final longest = decoded.width > decoded.height
        ? decoded.width
        : decoded.height;
    final scaled = longest > dimension
        ? (decoded.width >= decoded.height
            ? img.copyResize(decoded, width: dimension)
            : img.copyResize(decoded, height: dimension))
        : decoded;

    // Transparent PNG avatars become white-backed JPEGs.
    final background = img.Image(width: scaled.width, height: scaled.height);
    img.fill(background, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(background, scaled);
    for (final quality in [80, 65, 50]) {
      final compressed =
          Uint8List.fromList(img.encodeJpg(background, quality: quality));
      if (compressed.lengthInBytes <= maximumBytes) return compressed;
    }
  }
  throw const FormatException('Profile picture is too complex to compress.');
}
