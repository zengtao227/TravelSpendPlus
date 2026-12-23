// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'TravelSpendPlus';

  @override
  String get categoryFood => '餐饮';

  @override
  String get categoryDrinks => '饮品';

  @override
  String get categoryTransport => '交通';

  @override
  String get categoryFlight => '机票';

  @override
  String get categoryLodging => '住宿';

  @override
  String get categoryShopping => '购物';

  @override
  String get categoryEntertainment => '娱乐';

  @override
  String get categorySightseeing => '观光';

  @override
  String get categoryOther => '其他';

  @override
  String get newTrip => '新建行程';

  @override
  String get editTrip => '编辑行程';

  @override
  String get tripName => '行程名称';

  @override
  String get startDate => '开始日期';

  @override
  String get endDate => '结束日期';

  @override
  String get totalBudget => '总预算';

  @override
  String get trackBudget => '设置预算';

  @override
  String get homeCurrency => '本位币';

  @override
  String get createTrip => '创建行程';

  @override
  String get saveChanges => '保存修改';

  @override
  String get errorEnterTripName => '请输入行程名称';

  @override
  String get errorPositiveAmount => '请输入大于0的金额';

  @override
  String get errorEndDateBeforeStart => '结束日期不能早于开始日期';

  @override
  String get addExpense => '记一笔';

  @override
  String get editExpense => '编辑支出';

  @override
  String get category => '类别';

  @override
  String get amount => '金额';

  @override
  String get currency => '币种';

  @override
  String get description => '备注';

  @override
  String get date => '日期';

  @override
  String get statusPlanned => '计划中';

  @override
  String get statusActual => '已发生';

  @override
  String get saveExpense => '保存';

  @override
  String get errorSelectCategory => '请选择类别';

  @override
  String get addCategory => '添加分类';

  @override
  String get categoryName => '分类名称';

  @override
  String get errorEnterCategoryName => '请输入分类名称';

  @override
  String get errorDuplicateCategory => '这个分类已经存在了';

  @override
  String get errorPositiveRate => '请输入大于0的汇率';

  @override
  String exchangeRatePrompt(String currency, String homeCurrency) {
    return '1 $currency = ? $homeCurrency';
  }

  @override
  String get checkMarketRate => '查市场价';

  @override
  String marketRateFound(String from, String rate, String to) {
    return '市场价：1 $from = $rate $to';
  }

  @override
  String get useThisRate => '使用';

  @override
  String get marketRateUnavailable => '查询失败，请手动输入';

  @override
  String get exchangeRates => '汇率设置';

  @override
  String get addRate => '添加汇率';

  @override
  String get newCurrency => '币种(3位代码)';

  @override
  String get saveRate => '保存汇率';

  @override
  String get changeHomeCurrency => '修改本位币';

  @override
  String get newHomeCurrency => '新本位币';

  @override
  String oldToNewRateLabel(String oldCurrency, String newCurrency) {
    return '1 $oldCurrency = ? $newCurrency';
  }

  @override
  String get confirmChangeCurrency => '确认修改';

  @override
  String get changeCurrencyWarning => '会按你填的换算率，重新计算总预算和所有支出的金额。';

  @override
  String get errorSameCurrency => '这已经是当前的本位币了，请换一个币种';

  @override
  String daysUntilDeparture(int days) {
    return '距出发还有 $days 天';
  }

  @override
  String tripLengthDays(int days) {
    return '$days天';
  }

  @override
  String get tripFinished => '行程已结束';

  @override
  String dailyBudgetRemaining(String amount) {
    return '每日剩余预算：$amount/天';
  }

  @override
  String get totalSpentLabel => '本次总花费';

  @override
  String get avgPerDayLabel => '截至今日平均';

  @override
  String get plannedLabel => '计划中';

  @override
  String get actualLabel => '已发生';

  @override
  String get remainingLabel => '预计还剩';

  @override
  String get viewInCurrency => '查看币种';

  @override
  String setAsHomeCurrencyPrompt(String currency) {
    return '要把「$currency」设为这个行程的本位币吗？';
  }

  @override
  String get viewOnly => '仅查看';

  @override
  String get spendingByCategory => '支出分类';

  @override
  String get noExpensesYet => '还没有记账';

  @override
  String get expenses => '支出明细';

  @override
  String get markAsSpent => '标记为已发生';

  @override
  String get markAsSpentPrompt => '如果实际金额和预估不一样可以在这里改，不改也可以。';

  @override
  String get confirm => '确认';

  @override
  String get cancel => '取消';

  @override
  String get language => '语言';

  @override
  String get systemLanguage => '跟随系统';

  @override
  String get myTrips => '我的行程';

  @override
  String get noTripsYet => '还没有行程，点右下角开始规划你的第一趟旅行';

  @override
  String get plannedTotal => '已计划';

  @override
  String get spentTotal => '已花费';

  @override
  String get backupAll => '完整备份';

  @override
  String get restoreFromBackup => '从备份恢复';

  @override
  String importSuccess(int count) {
    return '已恢复 $count 个行程';
  }

  @override
  String get errorImportParseFailed => '备份文件无法读取，请确认选择的是本 App 导出的备份文件';

  @override
  String get errorImportUnsupportedVersion => '这个备份文件是更新版本的 App 导出的，请先升级 App';

  @override
  String get errorExportFailed => '导出失败，请重试';

  @override
  String get exportTripCsv => '导出为表格';

  @override
  String get deleteTrip => '删除行程';

  @override
  String deleteTripConfirm(String name) {
    return '确定要删除「$name」吗？删除后无法恢复，行程里的所有记录都会一起删掉。';
  }

  @override
  String get deleteExpense => '删除支出';

  @override
  String get deleteExpenseConfirm => '确定要删除这笔支出吗？删除后无法恢复。';

  @override
  String get csvHeaderDate => '日期';

  @override
  String get csvHeaderEndDate => '结束日期';

  @override
  String get csvHeaderCategory => '类别';

  @override
  String get csvHeaderStatus => '状态';

  @override
  String get csvHeaderDescription => '备注';

  @override
  String get csvHeaderLocation => '地点';

  @override
  String get csvHeaderAmount => '金额';

  @override
  String get csvHeaderCurrency => '币种';

  @override
  String get csvHeaderAmountInHomeCurrency => '折合本位币金额';

  @override
  String get location => '地点';

  @override
  String get locationHint => '比如城市';

  @override
  String get spendingByLocation => '按地点统计支出';

  @override
  String get groupByCategory => '分类';

  @override
  String get groupByLocation => '地点';

  @override
  String get noLocation => '未填写地点';

  @override
  String get excludeFromChart => '从图表中排除';

  @override
  String get fullTripAverageLabel => '全行程日均';

  @override
  String expenseDailyAverage(String amount, int days) {
    return '此项日均 $amount，共 $days 天';
  }

  @override
  String dailyActualTotal(String amount) {
    return '当天实际合计：$amount';
  }

  @override
  String dailyPlannedTotal(String amount) {
    return '计划合计：$amount';
  }

  @override
  String get manageCategories => '管理分类';

  @override
  String get chooseCategoryIcon => '选择图标';

  @override
  String get hiddenCategory => '已隐藏';

  @override
  String get restoreCategory => '恢复';

  @override
  String hideCategoryConfirm(String name) {
    return '从新支出的选项中隐藏“$name”？已有费用的分类和金额会保留。';
  }

  @override
  String get errorSaveCategory => '无法保存分类，请重试';

  @override
  String get deleteCategory => '删除分类';

  @override
  String deleteCategoryConfirm(String name) {
    return '删除「$name」？删除后无法恢复。';
  }

  @override
  String moveCategoryExpenses(int count) {
    return '这个分类有 $count 笔支出。删除前请将它们转到其他分类，金额和日期保持不变。';
  }

  @override
  String get replacementCategory => '将支出转到';

  @override
  String get errorDeleteCategory => '无法删除分类，未保存任何更改。';

  @override
  String get carRental24Hours => '租车（按 24 小时）';

  @override
  String get carRental24HoursHint => '每满 24 小时算一天，不足 24 小时也算一天，费用从取车日开始分摊。';

  @override
  String get pickupDate => '取车日期';

  @override
  String get returnDate => '还车日期';

  @override
  String get pickupTime => '取车时间';

  @override
  String get returnTime => '还车时间';

  @override
  String get errorRentalReturnTime => '还车日期和时间必须晚于取车。';

  @override
  String rentalDays(int count) {
    return '租车：$count 天';
  }

  @override
  String get errorPhotoSaveFailed => '无法保存这张照片，请换一张或移除照片。';

  @override
  String recalculateAtTripRate(String rate) {
    return '按行程当前汇率重新折算（$rate）';
  }
}
