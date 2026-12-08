import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vinyl_price/models/release.dart';
import 'package:vinyl_price/services/recent_store.dart';
import 'package:vinyl_price/services/watchlist_store.dart';
import 'package:vinyl_price/widgets/watchlist_widgets.dart';

SearchItem _item(int id) => SearchItem.fromJson({'id': id, 'artist': 'Artist $id', 'title': 'Album $id'});

void main() {
  final store = WatchlistStore.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.resetForTest();
  });

  test('처음에는 지울 수 없는 기본 "관심 목록"만 있다', () async {
    await store.ensureLoaded();
    expect(store.folders.map((f) => f.name), ['관심 목록']);
    await store.deleteFolder(WatchlistStore.defaultFolderId);
    expect(store.folders.length, 1);
  });

  test('폴더 이름은 1~8자 (한글·영어), 같은 이름은 안 됨', () async {
    await store.ensureLoaded();
    expect(store.checkName('   '), FolderNameProblem.empty);
    expect(store.checkName('재즈명반모음집입니'), FolderNameProblem.tooLong); // 9자
    expect(store.checkName('재즈명반모음집입'), isNull); // 8자
    expect(store.checkName('CityPop!'), isNull); // 8자
    expect(store.checkName('CityPop!!'), FolderNameProblem.tooLong);
    await store.createFolder('  재즈  ');
    expect(store.folders.last.name, '재즈');
    expect(store.checkName('재즈'), FolderNameProblem.duplicate);
    expect(() => store.createFolder('관심 목록'), throwsArgumentError);
  });

  test('폴더는 제한 없이 만들고 지울 수 있고, 다시 켜도 남아 있다', () async {
    await store.ensureLoaded();
    for (var i = 0; i < 30; i++) {
      await store.createFolder('폴더$i');
    }
    expect(store.folders.length, 31);
    final jazz = await store.createFolder('Jazz');
    await store.add(jazz.id, _item(1));
    await store.add(store.defaultFolder.id, _item(1));
    await store.add(store.defaultFolder.id, _item(2));
    await store.deleteFolder(store.folders[1].id);

    // 앱을 껐다 켠 것처럼 다시 읽기
    store.resetForTest();
    await store.ensureLoaded();
    expect(store.folders.length, 31);
    expect(store.folders.first.isDefault, isTrue);
    expect(store.folderById(jazz.id)!.items.map((e) => e.id), [1]);
    expect(store.defaultFolder.items.map((e) => e.id), [2, 1]); // 최근에 넣은 것이 앞

    await store.deleteFolder(jazz.id);
    expect(store.isWatched(1), isTrue); // 기본 폴더에는 남아 있음
    await store.removeEverywhere(1);
    expect(store.isWatched(1), isFalse);
  });

  test('setFolders: 고른 폴더에만 담긴다', () async {
    await store.ensureLoaded();
    final a = await store.createFolder('A');
    final b = await store.createFolder('B');
    await store.setFolders(_item(7), {a.id, b.id});
    expect(store.foldersContaining(7), {a.id, b.id});
    await store.setFolders(_item(7), {WatchlistStore.defaultFolderId});
    expect(store.foldersContaining(7), {WatchlistStore.defaultFolderId});
    await store.setFolders(_item(7), {});
    expect(store.isWatched(7), isFalse);
  });

  test('최근 검색은 같은 음반을 다시 열면 맨 앞으로, 하나씩 지울 수 있다', () async {
    for (var i = 1; i <= 8; i++) {
      await RecentStore.add(_item(i));
    }
    await RecentStore.add(_item(3));
    final list = await RecentStore.load();
    expect(list.take(6).map((e) => e.id), [3, 8, 7, 6, 5, 4]);
    await RecentStore.remove(8);
    expect((await RecentStore.load()).take(3).map((e) => e.id), [3, 7, 6]);
  });

  testWidgets('별을 누르면 관심 목록에 들어가고, 다시 누르면 빠진다', (tester) async {
    await store.ensureLoaded();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ReleaseTile(item: _item(5), onTap: () {})),
    ));
    expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
    await tester.tap(find.byType(StarButton));
    await tester.pumpAndSettle();
    expect(store.isWatched(5), isTrue);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    await tester.tap(find.byType(StarButton));
    await tester.pumpAndSettle();
    expect(store.isWatched(5), isFalse);
  });

  testWidgets('폴더가 있으면 별을 누를 때 폴더를 고른다', (tester) async {
    await store.ensureLoaded();
    final jazz = await store.createFolder('Jazz');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ReleaseTile(item: _item(9), onTap: () {})),
    ));
    await tester.tap(find.byType(StarButton));
    await tester.pumpAndSettle();
    expect(find.text('어느 폴더에 넣을까요?'), findsOneWidget);
    await tester.tap(find.text('Jazz'));
    await tester.pump();
    await tester.tap(find.text('완료'));
    await tester.pumpAndSettle();
    expect(store.foldersContaining(9), {WatchlistStore.defaultFolderId, jazz.id});
  });

  testWidgets('새 폴더 이름은 8자까지만 입력된다', (tester) async {
    await store.ensureLoaded();
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => TextButton(onPressed: () => showCreateFolderDialog(context), child: const Text('go'))),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '여름에듣는시티팝모음');
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '여름에듣는시티팝');
    await tester.tap(find.text('만들기'));
    await tester.pumpAndSettle();
    expect(store.folders.last.name, '여름에듣는시티팝');
  });
}
