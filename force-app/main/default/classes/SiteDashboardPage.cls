public class SiteDashboardPage {
  @AuraEnabled
  public List<SiteDashboardRow> items { get; private set; }
  @AuraEnabled
  public Integer total { get; private set; }
  @AuraEnabled
  public Integer pageNumber { get; private set; }
  @AuraEnabled
  public Integer pageSize { get; private set; }
  @AuraEnabled
  public Datetime serverTime { get; private set; }
  public SiteDashboardPage(
    List<SiteDashboardRow> items,
    Integer total,
    Integer pageNumber,
    Integer pageSize,
    Datetime serverTime
  ) {
    this.items = items;
    this.total = total;
    this.pageNumber = pageNumber;
    this.pageSize = pageSize;
    this.serverTime = serverTime;
  }
}
