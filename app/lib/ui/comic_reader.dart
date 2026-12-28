import '../data/models.dart';
import 'widgets.dart';

class ComicReader extends StatelessWidget {
  const ComicReader({super.key, required this.item, this.page});
  final Item item;
  final int? page;
  @override
  Widget build(BuildContext context) => A4Page(bar: TopBar(item.title), children: const []);
}
