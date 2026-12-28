import '../data/models.dart';
import 'widgets.dart';

class PdfReader extends StatelessWidget {
  const PdfReader({super.key, required this.item, this.place});
  final Item item;
  final Map<String, dynamic>? place;
  @override
  Widget build(BuildContext context) => A4Page(bar: TopBar(item.title), children: const []);
}
