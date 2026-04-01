import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Importando suas chaves separadas
import 'firebase_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    await Firebase.initializeApp(options: firebaseOptionsWeb);
  } else {
    await Firebase.initializeApp();
  }

  runApp(const TransporteApp());
}

class TransporteApp extends StatelessWidget {
  const TransporteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Controle de Van',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.purple,
          primary: Colors.purple,
          secondary: Colors.pinkAccent,
        ),
        useMaterial3: true,
      ),
      home: const DashboardScreen(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int mesSelecionado = DateTime.now().month;
  int anoAtual = DateTime.now().year;
  String textoBusca = "";

  final List<String> nomesMeses = [
    "",
    "Janeiro",
    "Fevereiro",
    "Março",
    "Abril",
    "Maio",
    "Junho",
    "Julho",
    "Agosto",
    "Setembro",
    "Outubro",
    "Novembro",
    "Dezembro",
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Gestão da Van',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.purple,
      ),
      body: Column(
        children: [
          // BARRA DE BUSCA E FILTRO
          Container(
            padding: const EdgeInsets.all(16.0),
            color: Colors.purple.shade50,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: "Buscar aluno...",
                      prefixIcon: const Icon(
                        Icons.search,
                        color: Colors.purple,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (valor) =>
                        setState(() => textoBusca = valor.toLowerCase()),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: mesSelecionado,
                      items: List.generate(
                        12,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(nomesMeses[i + 1]),
                        ),
                      ),
                      onChanged: (n) => setState(() => mesSelecionado = n!),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // LISTA E RESUMO
          Expanded(
            child: StreamBuilder(
              stream: FirebaseFirestore.instance
                  .collection('alunos')
                  .snapshots(),
              builder: (context, AsyncSnapshot<QuerySnapshot> snapshot) {
                if (!snapshot.hasData)
                  return const Center(child: CircularProgressIndicator());

                var alunos = snapshot.data!.docs.where((doc) {
                  var d = doc.data() as Map<String, dynamic>;
                  return d['nome'].toString().toLowerCase().contains(
                        textoBusca,
                      ) &&
                      d['status'] == 'ativo';
                }).toList();

                double recebido = 0;
                double pendente = 0;

                for (var doc in alunos) {
                  var d = doc.data() as Map<String, dynamic>;
                  bool pago =
                      d['pagamentos']?[anoAtual.toString()]?[mesSelecionado
                          .toString()] ??
                      false;
                  pago
                      ? recebido += (d['valor'] ?? 0)
                      : pendente += (d['valor'] ?? 0);
                }

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          _buildSummaryCard(
                            "Recebido (${nomesMeses[mesSelecionado]})",
                            "R\$ $recebido",
                            Colors.purple.shade100,
                            Colors.purple,
                          ),
                          const SizedBox(width: 10),
                          _buildSummaryCard(
                            "A Receber",
                            "R\$ $pendente",
                            Colors.pink.shade100,
                            Colors.pink,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: alunos.length,
                        itemBuilder: (context, index) {
                          var data =
                              alunos[index].data() as Map<String, dynamic>;
                          var id = alunos[index].id;
                          bool isPago =
                              data['pagamentos']?[anoAtual
                                  .toString()]?[mesSelecionado.toString()] ??
                              false;

                          return Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            color: isPago
                                ? Colors.purple.shade50
                                : Colors.pink.shade50,
                            child: ListTile(
                              onTap: () =>
                                  _abrirHistoricoAluno(context, id, data),
                              leading: Icon(
                                isPago ? Icons.check_circle : Icons.warning,
                                color: isPago ? Colors.purple : Colors.pink,
                              ),
                              title: Text(
                                data['nome'] ?? 'Sem nome',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text("Vence dia ${data['vencimento']}"),
                              // TRAILING ATUALIZADO COM ÍCONES DIRETOS
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  isPago
                                      ? const Text(
                                          "PAGO",
                                          style: TextStyle(
                                            color: Colors.purple,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        )
                                      : ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.pink,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                          ),
                                          onPressed: () => _alternarPagamento(
                                            id,
                                            mesSelecionado,
                                            false,
                                          ),
                                          child: const Text(
                                            "Cobrar",
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                  const SizedBox(width: 8),
                                  // Botão Editar direto
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit,
                                      color: Colors.purple,
                                      size: 20,
                                    ),
                                    onPressed: () => _abrirFormularioEdicao(
                                      context,
                                      id,
                                      data,
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                                  const SizedBox(width: 8),
                                  // Botão Excluir direto
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.pink,
                                      size: 20,
                                    ),
                                    onPressed: () => _confirmarExclusao(
                                      context,
                                      id,
                                      data['nome'],
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _abrirFormularioAdicionar(context),
        backgroundColor: Colors.purple,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  // --- FUNÇÕES AUXILIARES ---

  Widget _buildSummaryCard(
    String label,
    String value,
    Color bgColor,
    Color textColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                color: textColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _alternarPagamento(String id, int mes, bool status) {
    FirebaseFirestore.instance.collection('alunos').doc(id).set({
      'pagamentos': {
        anoAtual.toString(): {mes.toString(): !status},
      },
    }, SetOptions(merge: true));
  }

  void _confirmarExclusao(BuildContext context, String id, String nome) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Excluir Aluno?"),
        content: Text("Deseja realmente remover $nome?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text("Não"),
          ),
          TextButton(
            onPressed: () {
              FirebaseFirestore.instance.collection('alunos').doc(id).delete();
              Navigator.pop(c);
            },
            child: const Text("Sim, Excluir"),
          ),
        ],
      ),
    );
  }

  void _abrirFormularioEdicao(
    BuildContext context,
    String id,
    Map<String, dynamic> data,
  ) {
    TextEditingController nC = TextEditingController(text: data['nome']);
    TextEditingController vC = TextEditingController(
      text: data['valor'].toString(),
    );
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(c).viewInsets.bottom,
          left: 20,
          right: 20,
          top: 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Editar Aluno",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            TextField(
              controller: nC,
              decoration: const InputDecoration(labelText: "Nome"),
            ),
            TextField(
              controller: vC,
              decoration: const InputDecoration(labelText: "Valor"),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.purple,
                minimumSize: const Size(double.infinity, 50),
              ),
              onPressed: () {
                FirebaseFirestore.instance.collection('alunos').doc(id).update({
                  'nome': nC.text,
                  'valor': double.tryParse(vC.text) ?? 0,
                });
                Navigator.pop(c);
              },
              child: const Text(
                "Salvar Alterações",
                style: TextStyle(color: Colors.white),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _abrirHistoricoAluno(
    BuildContext context,
    String id,
    Map<String, dynamic> data,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (c) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              data['nome'],
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            Expanded(
              child: ListView.builder(
                itemCount: DateTime.now().month,
                itemBuilder: (c, i) {
                  int m = i + 1;
                  bool p =
                      data['pagamentos']?[anoAtual.toString()]?[m.toString()] ??
                      false;
                  return ListTile(
                    title: Text(nomesMeses[m]),
                    trailing: Switch(
                      value: p,
                      onChanged: (v) {
                        _alternarPagamento(id, m, p);
                        Navigator.pop(c);
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _abrirFormularioAdicionar(BuildContext context) {
    String n = "";
    double v = 150;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(c).viewInsets.bottom,
          left: 20,
          right: 20,
          top: 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Novo Aluno",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            TextField(
              decoration: const InputDecoration(labelText: "Nome"),
              onChanged: (val) => n = val,
            ),
            TextField(
              decoration: const InputDecoration(labelText: "Valor"),
              keyboardType: TextInputType.number,
              onChanged: (val) => v = double.tryParse(val) ?? 150,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.purple,
                minimumSize: const Size(double.infinity, 50),
              ),
              onPressed: () {
                FirebaseFirestore.instance.collection('alunos').add({
                  'nome': n,
                  'valor': v,
                  'status': 'ativo',
                  'vencimento': 10,
                  'pagamentos': {},
                });
                Navigator.pop(c);
              },
              child: const Text(
                "Cadastrar Aluno",
                style: TextStyle(color: Colors.white),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
