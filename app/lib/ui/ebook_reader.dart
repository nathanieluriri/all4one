import '../data/models.dart';
import 'widgets.dart';

class EbookReader extends StatelessWidget {
  const EbookReader({super.key, required this.item, this.place, this.narrate = false});
  final Item item;
  final Map<String, dynamic>? place;
  final bool narrate;
  @override
  Widget build(BuildContext context) => A4Page(bar: TopBar(item.title), children: const []);
}
