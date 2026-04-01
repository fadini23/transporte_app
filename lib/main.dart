import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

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

  // --- VARIÁVEIS DE FILTRO ---
  String textoBusca = "";
  int? filtroAnoEscolar; // null = Todos
  String filtroStatus = 'Todos'; // 'Todos', 'Pagos', 'Devendo'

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
  void initState() {
    super.initState();
    _verificarViradaDeAnoAutomatica();
  }

  void _verificarViradaDeAnoAutomatica() async {
    var metaDoc = FirebaseFirestore.instance
        .collection('metadata')
        .doc('sistema');
    var snapshot = await metaDoc.get();
    int ultimoAnoProcessado =
        snapshot.data()?['ultimo_ano_processado'] ?? DateTime.now().year;

    if (DateTime.now().year > ultimoAnoProcessado) {
      var query = await FirebaseFirestore.instance
          .collection('alunos')
          .where('status', isEqualTo: 'ativo')
          .get();
      WriteBatch batch = FirebaseFirestore.instance.batch();
      for (var doc in query.docs) {
        int anoEscolar = doc.data()['ano'] ?? 1;
        if (anoEscolar < 3) {
          batch.update(doc.reference, {'ano': anoEscolar + 1});
        } else {
          batch.update(doc.reference, {'status': 'concluido'});
        }
      }
      batch.update(metaDoc, {'ultimo_ano_processado': DateTime.now().year});
      await batch.commit();
    }
  }

  bool _isValidCPF(String cpf) {
    cpf = cpf.replaceAll(RegExp(r'\D'), '');
    if (cpf.length != 11 || RegExp(r'^(\d)\1+$').hasMatch(cpf)) return false;
    List<int> d = cpf.split('').map((e) => int.parse(e)).toList();
    int s1 = 0;
    for (int i = 0; i < 9; i++) s1 += d[i] * (10 - i);
    int r1 = (s1 * 10) % 11;
    if (r1 == 10) r1 = 0;
    if (r1 != d[9]) return false;
    int s2 = 0;
    for (int i = 0; i < 10; i++) s2 += d[i] * (11 - i);
    int r2 = (s2 * 10) % 11;
    if (r2 == 10) r2 = 0;
    return r2 == d[10];
  }

  // --- GERAÇÃO E DOWNLOAD DE RELATÓRIO PDF ---
  Future<void> _gerarRelatorioPDF(
    List<QueryDocumentSnapshot> alunosDocs,
  ) async {
    final pdf = pw.Document();
    List<Map<String, dynamic>> adimplentes = [];
    List<Map<String, dynamic>> inadimplentes = [];
    double totalDivida = 0;

    for (var doc in alunosDocs) {
      var d = doc.data() as Map<String, dynamic>;
      if (d['status'] != 'ativo')
        continue; // Garante que só os ativos entram no PDF

      List<String> mesesEmAberto = [];
      double dividaDesteAluno = 0;

      for (int m = 1; m <= mesSelecionado; m++) {
        bool pago =
            d['pagamentos']?[anoAtual.toString()]?[m.toString()] ?? false;
        if (!pago) {
          mesesEmAberto.add(nomesMeses[m]);
          dividaDesteAluno += (d['valor'] ?? 0);
        }
      }

      if (mesesEmAberto.isEmpty) {
        adimplentes.add(d);
      } else {
        d['meses_em_aberto_str'] = mesesEmAberto.join(', ');
        d['divida_total'] = dividaDesteAluno;
        inadimplentes.add(d);
        totalDivida += dividaDesteAluno;
      }
    }

    pdf.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              "Relatorio de Inadimplencia - Acumulado ate ${nomesMeses[mesSelecionado]} de $anoAtual",
            ),
          ),
          pw.SizedBox(height: 20),
          pw.Text(
            "ADIMPLENTES (Tudo em dia)",
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.green,
            ),
          ),
          pw.Divider(),
          ...adimplentes.map((a) => pw.Text("${a['nome']} - OK")),
          pw.SizedBox(height: 30),
          pw.Text(
            "INADIMPLENTES (Pendencias encontradas)",
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.red,
            ),
          ),
          pw.Divider(),
          ...inadimplentes.map(
            (a) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  "${a['nome']} - CPF: ${a['cpf'] ?? 'N/A'}",
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  "Meses em atraso: ${a['meses_em_aberto_str']}",
                  style: const pw.TextStyle(color: PdfColors.red800),
                ),
                pw.Text("Divida acumulada do aluno: R\$ ${a['divida_total']}"),
                pw.SizedBox(height: 10),
              ],
            ),
          ),
          pw.SizedBox(height: 20),
          pw.Divider(),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              "Total em Aberto: R\$ $totalDivida",
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename:
          'relatorio_inadimplencia_${nomesMeses[mesSelecionado]}_$anoAtual.pdf',
    );
  }

  // --- PAINEL DE FILTROS ---
  void _abrirPainelFiltros() {
    showModalBottomSheet(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Filtros Avançados",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.purple,
                ),
              ),
              const Divider(),
              const SizedBox(height: 10),

              const Text(
                "Série Escolar:",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 8,
                children: [null, 1, 2, 3].map((ano) {
                  return ChoiceChip(
                    label: Text(ano == null ? "Todos" : "$anoº Ano"),
                    selected: filtroAnoEscolar == ano,
                    onSelected: (selected) {
                      setModalState(
                        () => filtroAnoEscolar = selected ? ano : null,
                      );
                      setState(() {});
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              const Text(
                "Situação (no mês selecionado):",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 8,
                children: ['Todos', 'Pagos', 'Devendo'].map((status) {
                  return ChoiceChip(
                    label: Text(status),
                    selected: filtroStatus == status,
                    selectedColor: status == 'Pagos'
                        ? Colors.green.shade200
                        : status == 'Devendo'
                        ? Colors.red.shade200
                        : Colors.purple.shade100,
                    onSelected: (selected) {
                      setModalState(() => filtroStatus = status);
                      setState(() {});
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purple,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    "Aplicar Filtros",
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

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
      body: StreamBuilder(
        stream: FirebaseFirestore.instance.collection('alunos').snapshots(),
        builder: (context, AsyncSnapshot<QuerySnapshot> snapshot) {
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());

          double faturamentoAnual = 0;
          double recebidoMes = 0;
          double pendenteMes = 0;

          // 1. APLICAR OS FILTROS NA LISTA
          var alunosFiltrados = snapshot.data!.docs.where((doc) {
            var d = doc.data() as Map<String, dynamic>;
            if (d['status'] != 'ativo') return false;

            // Filtro de Busca por Nome
            bool passaBusca = d['nome'].toString().toLowerCase().contains(
              textoBusca,
            );

            // Filtro de Ano Escolar
            bool passaAno =
                filtroAnoEscolar == null || d['ano'] == filtroAnoEscolar;

            // Filtro de Pagamento
            bool pagoNoMes =
                d['pagamentos']?[anoAtual.toString()]?[mesSelecionado
                    .toString()] ??
                false;
            bool passaPagamento = true;
            if (filtroStatus == 'Pagos') passaPagamento = pagoNoMes;
            if (filtroStatus == 'Devendo') passaPagamento = !pagoNoMes;

            return passaBusca && passaAno && passaPagamento;
          }).toList();

          // 2. CÁLCULO DAS MÉTRICAS (Feito em TODOS os alunos ativos)
          for (var doc in snapshot.data!.docs) {
            var d = doc.data() as Map<String, dynamic>;
            if (d['status'] != 'ativo') continue;

            double valorAluno = (d['valor'] ?? 0);

            // Calcula métricas do Mês
            bool pagoNoMes =
                d['pagamentos']?[anoAtual.toString()]?[mesSelecionado
                    .toString()] ??
                false;
            pagoNoMes ? recebidoMes += valorAluno : pendenteMes += valorAluno;

            // Calcula Faturamento Anual
            for (int m = 1; m <= 12; m++) {
              if (d['pagamentos']?[anoAtual.toString()]?[m.toString()] ==
                  true) {
                faturamentoAnual += valorAluno;
              }
            }
          }

          return Column(
            children: [
              // Barra de Busca e Menu de Filtros
              Container(
                padding: const EdgeInsets.all(16.0),
                color: Colors.purple.shade50,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: "Buscar...",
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
                        onChanged: (v) =>
                            setState(() => textoBusca = v.toLowerCase()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: Icon(
                        Icons.filter_list,
                        color:
                            (filtroAnoEscolar != null ||
                                filtroStatus != 'Todos')
                            ? Colors.pink
                            : Colors.purple,
                        size: 30,
                      ),
                      tooltip: "Filtros",
                      onPressed: _abrirPainelFiltros,
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.picture_as_pdf,
                        color: Colors.purple,
                        size: 30,
                      ),
                      tooltip: "Baixar Relatório",
                      onPressed: () => _gerarRelatorioPDF(snapshot.data!.docs),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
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

              // RESUMO FINANCEIRO RESPONSIVO
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    _buildSummaryCard(
                      "Recebido",
                      "R\$ $recebidoMes",
                      Colors.purple.shade100,
                      Colors.purple,
                    ),
                    const SizedBox(width: 8),
                    _buildSummaryCard(
                      "A Receber",
                      "R\$ $pendenteMes",
                      Colors.pink.shade100,
                      Colors.pink,
                    ),
                    const SizedBox(width: 8),
                    _buildSummaryCard(
                      "Anual",
                      "R\$ $faturamentoAnual",
                      Colors.amber.shade100,
                      Colors.orange.shade900,
                    ),
                  ],
                ),
              ),

              // Lista de Alunos Filtrada
              Expanded(
                child: alunosFiltrados.isEmpty
                    ? const Center(
                        child: Text(
                          "Nenhum aluno encontrado com estes filtros.",
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        itemCount: alunosFiltrados.length,
                        itemBuilder: (context, index) {
                          var data =
                              alunosFiltrados[index].data()
                                  as Map<String, dynamic>;
                          var id = alunosFiltrados[index].id;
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
                              subtitle: Text(
                                "Tel: ${data['telefone'] ?? '---'} | ${data['ano']}º Ano\nVence dia ${data['vencimento']}",
                              ),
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
                                  ),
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
      floatingActionButton: FloatingActionButton(
        onPressed: () => _abrirFormularioAdicionar(context),
        backgroundColor: Colors.purple,
        child: const Icon(Icons.person_add, color: Colors.white),
      ),
    );
  }

  // --- WIDGETS E FUNÇÕES AUXILIARES ---

  // CARD RESPONSIVO COM EXPANDED
  Widget _buildSummaryCard(
    String label,
    String value,
    Color bgColor,
    Color textColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: textColor,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  void _abrirFormularioAdicionar(BuildContext context) {
    String n = "";
    double v = 150;
    String cpf = "";
    String tel = "";
    int ano = 1;
    int venc = 10;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setST) => Padding(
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
                decoration: const InputDecoration(labelText: "Nome Completo"),
                onChanged: (val) => n = val,
              ),
              TextField(
                decoration: const InputDecoration(
                  labelText: "CPF (apenas números)",
                ),
                keyboardType: TextInputType.number,
                onChanged: (val) => cpf = val,
              ),
              TextField(
                decoration: const InputDecoration(
                  labelText: "Telefone / WhatsApp",
                ),
                keyboardType: TextInputType.phone,
                onChanged: (val) => tel = val,
              ),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: ano,
                      items: [1, 2, 3]
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text("$eº Ano"),
                            ),
                          )
                          .toList(),
                      onChanged: (val) => setST(() => ano = val!),
                      decoration: const InputDecoration(labelText: "Série"),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(labelText: "Dia Venc."),
                      keyboardType: TextInputType.number,
                      onChanged: (val) => venc = int.tryParse(val) ?? 10,
                    ),
                  ),
                ],
              ),
              TextField(
                decoration: const InputDecoration(
                  labelText: "Mensalidade (R\$)",
                ),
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
                  if (!_isValidCPF(cpf)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("CPF Inválido!"),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }
                  FirebaseFirestore.instance.collection('alunos').add({
                    'nome': n,
                    'valor': v,
                    'cpf': cpf,
                    'telefone': tel,
                    'ano': ano,
                    'vencimento': venc,
                    'status': 'ativo',
                    'pagamentos': {},
                  });
                  Navigator.pop(context);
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
      ),
    );
  }

  void _abrirFormularioEdicao(
    BuildContext context,
    String id,
    Map<String, dynamic> data,
  ) {
    TextEditingController nC = TextEditingController(text: data['nome']);
    TextEditingController cC = TextEditingController(text: data['cpf']);
    TextEditingController tC = TextEditingController(text: data['telefone']);
    TextEditingController vC = TextEditingController(
      text: data['valor'].toString(),
    );
    int ano = data['ano'] ?? 1;
    int venc = data['vencimento'] ?? 10;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setST) => Padding(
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
                decoration: const InputDecoration(labelText: "Nome Completo"),
              ),
              TextField(
                controller: cC,
                decoration: const InputDecoration(
                  labelText: "CPF (apenas números)",
                ),
                keyboardType: TextInputType.number,
              ),
              TextField(
                controller: tC,
                decoration: const InputDecoration(
                  labelText: "Telefone / WhatsApp",
                ),
                keyboardType: TextInputType.phone,
              ),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: ano,
                      items: [1, 2, 3]
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text("$eº Ano"),
                            ),
                          )
                          .toList(),
                      onChanged: (val) => setST(() => ano = val!),
                      decoration: const InputDecoration(labelText: "Série"),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: TextEditingController(text: venc.toString()),
                      decoration: const InputDecoration(labelText: "Dia Venc."),
                      keyboardType: TextInputType.number,
                      onChanged: (val) => venc = int.tryParse(val) ?? 10,
                    ),
                  ),
                ],
              ),
              TextField(
                controller: vC,
                decoration: const InputDecoration(
                  labelText: "Mensalidade (R\$)",
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple,
                  minimumSize: const Size(double.infinity, 50),
                ),
                onPressed: () {
                  if (!_isValidCPF(cC.text)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("CPF Inválido!"),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }
                  FirebaseFirestore.instance
                      .collection('alunos')
                      .doc(id)
                      .update({
                        'nome': nC.text,
                        'cpf': cC.text,
                        'telefone': tC.text,
                        'ano': ano,
                        'vencimento': venc,
                        'valor': double.tryParse(vC.text) ?? 0,
                      });
                  Navigator.pop(context);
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
      ),
    );
  }

  void _alternarPagamento(String id, int m, bool s) {
    FirebaseFirestore.instance.collection('alunos').doc(id).set({
      'pagamentos': {
        anoAtual.toString(): {m.toString(): !s},
      },
    }, SetOptions(merge: true));
  }

  void _confirmarExclusao(BuildContext context, String id, String n) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Excluir?"),
        content: Text("Deseja remover $n?"),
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
                      activeColor: Colors.purple,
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
}
