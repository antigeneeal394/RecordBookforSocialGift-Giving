import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppConstants, ReminderStatus } from '../constants/AppConstants';
import { ReminderEvent } from '../model/ReminderEvent';
import { Logger } from '../utils/Logger';
import { RdbHelper } from './RdbHelper';

export class ReminderDao {
  async queryAll(): Promise<ReminderEvent[]> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_REMINDERS);
      predicates.orderByAsc('event_date').orderByDesc('updated_at');
      resultSet = await store.query(predicates);
      const list: ReminderEvent[] = [];
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
      return list;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `queryAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询日程提醒失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async queryById(id: string): Promise<ReminderEvent | null> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_REMINDERS);
      predicates.equalTo('id', id);
      resultSet = await store.query(predicates);
      if (resultSet.goToNextRow()) {
        return this.readRow(resultSet);
      }
      return null;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `queryById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询提醒详情失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async upsert(event: ReminderEvent): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const existing: ReminderEvent | null = await this.queryById(event.id);
      const bucket: relationalStore.ValuesBucket = this.toValuesBucket(event);
      if (existing !== null) {
        const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_REMINDERS);
        predicates.equalTo('id', event.id);
        await store.update(bucket, predicates);
      } else {
        await store.insert(AppConstants.TABLE_REMINDERS, bucket);
      }
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `upsert failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`保存日程提醒失败: ${err.message}`);
    }
  }

  async updateStatus(id: string, status: ReminderStatus): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_REMINDERS);
      predicates.equalTo('id', id);
      const bucket: relationalStore.ValuesBucket = {
        status: status,
        updated_at: Date.now()
      };
      await store.update(bucket, predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `updateStatus failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`更新提醒状态失败: ${err.message}`);
    }
  }

  async updateSystemReminderId(id: string, reminderId: number): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_REMINDERS);
      predicates.equalTo('id', id);
      const bucket: relationalStore.ValuesBucket = {
        system_reminder_id: reminderId,
        updated_at: Date.now()
      };
      await store.update(bucket, predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `updateSystemReminderId failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`更新系统提醒ID失败: ${err.message}`);
    }
  }

  async deleteById(id: string): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_REMINDERS);
      predicates.equalTo('id', id);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `deleteById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`删除日程提醒失败: ${err.message}`);
    }
  }

  async clearAll(): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_REMINDERS);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `clearAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`清空日程提醒失败: ${err.message}`);
    }
  }

  private closeResultSet(resultSet: relationalStore.ResultSet | null): void {
    if (resultSet !== null) {
      try {
        resultSet.close();
      } catch (_closeErr) {
        Logger.warn('ReminderDao', 'Failed to close ResultSet');
      }
    }
  }

  private toValuesBucket(event: ReminderEvent): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      id: event.id,
      title: event.title,
      contact_name: event.contactName,
      relation_group: event.relationGroup,
      category: event.category,
      event_date: event.eventDate,
      lunar_date: event.lunarDate,
      planned_amount: event.plannedAmount,
      advance_days: event.advanceDays,
      system_reminder_id: event.systemReminderId,
      status: event.status,
      note: event.note,
      created_at: event.createdAt,
      updated_at: event.updatedAt
    };
    return bucket;
  }

  private readRow(rs: relationalStore.ResultSet): ReminderEvent {
    try {
      const event: ReminderEvent = new ReminderEvent();
      event.id = rs.getString(rs.getColumnIndex('id'));
      event.title = rs.getString(rs.getColumnIndex('title'));
      event.contactName = rs.getString(rs.getColumnIndex('contact_name'));
      event.relationGroup = rs.getString(rs.getColumnIndex('relation_group'));
      event.category = rs.getString(rs.getColumnIndex('category'));
      event.eventDate = rs.getString(rs.getColumnIndex('event_date'));
      event.lunarDate = rs.getString(rs.getColumnIndex('lunar_date'));
      event.plannedAmount = rs.getDouble(rs.getColumnIndex('planned_amount'));
      event.advanceDays = rs.getLong(rs.getColumnIndex('advance_days'));
      event.systemReminderId = rs.getLong(rs.getColumnIndex('system_reminder_id'));
      const statusRaw: string = rs.getString(rs.getColumnIndex('status'));
      if (statusRaw === ReminderStatus.DONE) {
        event.status = ReminderStatus.DONE;
      } else if (statusRaw === ReminderStatus.CANCELLED) {
        event.status = ReminderStatus.CANCELLED;
      } else {
        event.status = ReminderStatus.UPCOMING;
      }
      event.note = rs.getString(rs.getColumnIndex('note'));
      event.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
      event.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
      return event;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ReminderDao', `readRow failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`读取日程提醒失败: ${err.message}`);
    }
  }
}
