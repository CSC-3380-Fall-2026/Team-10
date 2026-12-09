import 'package:algolia_client_search/algolia_client_search.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart';

typedef SearchResult = Map<String, Object?>;

class SearchService {
  SearchClient? client;

  ///Enviornmental variable used to enable search index write and search; the Algolia ID for our project
  String? appIdKey = dotenv.env['ALGOLIA_APP_ID']?.trim();

  ///Enviornmental variable used to enable search index search
  String? searchKey = dotenv.env['ALGOLIA_SEARCH_ONLY_KEY']?.trim();

  ///Enviornmental variable used to enable search index writeIf we have time, hide this later for security reasons
  String? writeKey = dotenv.env['ALGOLIA_WRITE_KEY']?.trim();

  ///Initializes the client needed for algolia function
  SearchService() {
    getSearchClient("write");
  }

  ///Gets the client needed for algolia functions
  SearchClient? getSearchClient(String clientType) {
    if (appIdKey == null) {
      print("App ID api key null");
      return null;
    }
    if (clientType == "write") {
      if (writeKey == null) {
        print("Write api key null");
        return null;
      }
      client = SearchClient(
        appId: appIdKey!,
        apiKey: writeKey!,
        options: ClientOptions(
          connectTimeout: Duration(seconds: 15),
          writeTimeout: Duration(seconds: 25),
          readTimeout: Duration(seconds: 15),
        ),
      );
    } else {
      if (clientType == "search" && searchKey == null) {
        print("Search api key null");
        return null;
      }
      client = SearchClient(
        appId: appIdKey!,
        apiKey: searchKey!,
        options: ClientOptions(
          connectTimeout: Duration(seconds: 15),
          writeTimeout: Duration(seconds: 25),
          readTimeout: Duration(seconds: 15),
        ),
      );
    }
    return client;
  }

  ///Creates and index for searching. Neccessary for every time an event or club is added. type refers to event vs club, category is official vs casual
  ///When u want to edit an index, use this.
  Future<String> createIndex(
    String type,
    String title,
    String description,
    String id,
    List<String> tags,
    String category,
  ) async {
    try {
      getSearchClient("write");
      SaveObjectResponse response = await client!.saveObject(
        indexName: 'project_SEARCH',
        body: <String, Object>{
          'type': type,
          'objectID': id,
          'title': title,
          'description': description,
          'tags': tags,
          'category': category,
        },
      );
      await client!.waitTask(
        indexName: 'project_SEARCH',
        taskID: response.taskID,
      );
      debugPrint("Successfully indexed to Algolia via SearchClient!");
    } on Exception catch (e) {
      debugPrint("Network or Algolia issue while indexing: $e");
      return "";
    } on Error catch (e) {
      debugPrint("Algolia indexing failed, Error: $e");
      return "";
    }
    return id;
  }

  ///Deletes database object for searching
  Future<void> deleteIndex(String indexId) async {
    if (indexId == "") {
      return;
    }
    try {
      getSearchClient("write");
      await client!.deleteObject(
        indexName: 'project_SEARCH',
        objectID: indexId,
      );
      debugPrint("Successfully deleted from Algolia!");
    } on Exception catch (e) {
      debugPrint("Network or Algolia issue while deleting index: $e");
    } on Error catch (e) {
      debugPrint("Deletion failed, Error: $e");
    }
  }

  ///Takes user input, searches Algolia, and returns items ranked in relation to it. Has some page logic included.
  Future<List<SearchResult>>? search({
    required String input,
    String? type,
    List<String>? category,
    List<String>? selectedTags,
    int page = 0,
  }) async {
    try {
      if (searchKey == null) {
        print("SearchKey null.");
        return <SearchResult>[];
      }
      if (appIdKey == null) {
        print("appIdKey null.");
        return <SearchResult>[];
      }
      getSearchClient("search");
      List<String> conditions = <String>[];
      if (type != null && type.trim().isNotEmpty) {
        conditions.add("type:'${type.trim()}'");
      }
      if (category != null && category.isNotEmpty) {
        for (String cat in category) {
          if (cat.trim().isNotEmpty) {
            conditions.add("category:'${cat.trim()}'");
          }
        }
      }

      if (selectedTags != null && selectedTags.isNotEmpty) {
        for (String tag in selectedTags) {
          if (tag.trim().isNotEmpty) {
            conditions.add("tags:'${tag.trim()}'");
          }
        }
      }
      List<List<String>>? filters;
      if (conditions.isNotEmpty) {
        filters = conditions.map((String c) => <String>[c]).toList();
      }
      SearchMethodParams searchParams = SearchMethodParams(
        requests: <SearchForHits>[
          SearchForHits(
            indexName: 'project_SEARCH',
            query: input,
            facetFilters: filters,
            page: page,
            hitsPerPage: 20,
            typoTolerance: true,
            minWordSizefor1Typo:
                4, //Seems to be the recommended size to start for 1 typo
            minWordSizefor2Typos:
                7, //Seems to be the recommended size to start for 2 typos
          ),
        ],
      );
      SearchResponses searchResponse = await client!.search(
        searchMethodParams: searchParams,
      );
      SearchResult? result = searchResponse.results.first is SearchResult
          ? searchResponse.results.first as SearchResult
          : null;
      List<SearchResult> cleanedResults = <SearchResult>[];
      if (result != null) {
        //it wont let me just cast it as search result for some reason
        Object? allHits = result['hits'];
        List<SearchResult> hits = allHits is List
            ? allHits.whereType<SearchResult>().toList()
            : <SearchResult>[];
        if (hits.isNotEmpty) {
          for (SearchResult hit in hits) {
            cleanedResults.add(hit);
          }
        }
        return cleanedResults;
      }
    } on Exception catch (e) {
      debugPrint("Network issue while searching: $e");
      return <SearchResult>[];
    } on Error catch (e) {
      debugPrint("Search Failed. Error: $e");
      return <SearchResult>[];
    }
    return <SearchResult>[];
  }
}
