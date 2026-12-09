import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:tiger_den/models/event.dart';
import 'package:tiger_den/models/organization.dart';

import 'firestore_service.dart';

import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'dart:convert';

import 'package:flutter/material.dart';

///Manages image compression and upload
class ImageService {
  ///The service used to communicate with Cloud Firestore
  final FirebaseFirestore firestore = FirebaseFirestore.instance;

  ///User local directory used to temporarily store images for compression
  late Directory imageDir;

  ///Holds pre-made functions used to fetch things from our database
  FirestoreService fireService = FirestoreService();

  ///Disposes what is left over after
  Future<void> cleanUp() async {
    await destroyImageFolder();
  }

  ///Compresses image file and gives it a unique time based name
  Future<XFile?> compressFile(XFile? file) async {
    await makeImageFolder();
    String fileName = p.basename(file!.path);
    String targetPath = p.join(
      imageDir.path,
      "compressed_${fileName}_${DateTime.now().millisecondsSinceEpoch}.jpg"
          .trim(),
    );
    XFile? result = await FlutterImageCompress.compressAndGetFile(
      file.path,
      targetPath,
      quality: 75,
    );
    return result;
  }

  ///Makes user local folder to temporarily store images
  Future<void> makeImageFolder() async {
    Directory tempDir = await getTemporaryDirectory();
    String imageDirectoryPath = p.join(tempDir.path, 'image_cache');
    imageDir = Directory(imageDirectoryPath);

    if (!await imageDir.exists()) {
      await imageDir.create(recursive: true);
    }
  }

  ///Disposes temporary image folder and all its contents
  Future<void> destroyImageFolder() async {
    try {
      if (await imageDir.exists()) {
        await imageDir.delete(recursive: true);
      }
    } on Exception catch (e) {
      debugPrint("Error deleting image folder: $e");
    } on Error catch (e) {
      debugPrint("Error deleting image folder: $e");
    }
  }

  ///Uploads the selected file to Imgbb and returns its URL string.
  Future<String?> uploadImageToImgbb(XFile? image) async {
    XFile? ima = image;
    try {
      String? apiKey = dotenv.env['IMGBB_IMAGE_API_KEY']?.trim();
      if (apiKey == null) return null;
      final Uri uri = Uri.parse('https://api.imgbb.com/1/upload?key=$apiKey');
      if (ima == null) return null;

      final http.MultipartRequest request = http.MultipartRequest('POST', uri);
      request.files.add(await http.MultipartFile.fromPath('image', ima.path));

      final http.StreamedResponse streamedResponse = await request.send();
      final http.Response response = await http.Response.fromStream(
        streamedResponse,
      );
      print('Status code: ${response.statusCode}');
      print('Response body: ${response.body}');

      Map<String, Object?>? jsonData =
          jsonDecode(response.body) as Map<String, Object?>;
      Map<String, Object?>? data = jsonData['data'] as Map<String, Object?>?;
      Map<String, Object?>? image = data?['image'] as Map<String, Object?>?;
      String? url = image?['url'] as String?;

      if (url != null && url.isNotEmpty) {
        return url;
      } else {
        print("Failed to grab data from json");
        return null;
      }
    } on FormatException catch (e) {
      throw FormatException(
        'Unexpected Output. Imgbb is most likely down. Exact Error: $e',
      );
    } on Exception catch (e) {
      debugPrint('Network issue during ImgBB upload: $e');
      return null;
    } on Error catch (e) {
      debugPrint('Upload failed. Error: $e');
      return null;
    }
  }

  ///Gets the image url from events
  Future<String> getEventImageURL(String id) async {
    try {
      final Future<Event?> ev = fireService.getEvent(id);
      final Event? event = await ev;
      return event!.imageUrl!;
    } on Exception catch (e) {
      debugPrint("Connection issue, failed to grab event image url: $e");
      return "";
    } on Error catch (e) {
      debugPrint("Error: failed to grab event image url: $e");
      return "";
    }
  }

  ///Gets the image url from clubs
  Future<String> getClubImageURL(String id, bool isBanner) async {
    try {
      final Future<Organization?> cl = fireService.getOrganization(id);
      final Organization? club = await cl;
      if (isBanner) {
        return club!.bannerUrl!;
      }
      return club!.logoUrl!;
    } on Exception catch (e) {
      debugPrint("Connection issue, failed to grab club image url: $e");
      return "";
    } on Error catch (e) {
      debugPrint("Error: failed to grab club image url: $e");
      return "";
    }
  }
}
