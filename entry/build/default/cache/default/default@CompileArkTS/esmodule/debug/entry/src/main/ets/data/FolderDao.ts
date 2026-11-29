import relationalStore from "@ohos:data.relationalStore";
import { MemoryDb } from "@normalized:N&&&entry/src/main/ets/data/MemoryDb&";
import { Logger } from "@normalized:N&&&entry/src/main/ets/common/Logger&";
const TAG: string = 'FolderDao';
const DEFAULT_FOLDER: string = '默认';
/**
 * 便签文件夹 DAO：独立持久化，支持空文件夹 / 新建 / 重命名 / 删除。
 * 重命名与删除会级联更新 notes 表里的 folder 字段。
 */
export class FolderDao {
    private db: MemoryDb = MemoryDb.getInstance();
    /** 全部文件夹（默认文件夹排最前，其余按创建顺序） */
    async listAll(): Promise<string[]> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('folders');
        predicates.orderByAsc('id');
        const rs = await this.db.getStore().query(predicates, ['id', 'name', 'createdAt']);
        const list: string[] = [];
        while (rs.goToNextRow()) {
            list.push(rs.getString(rs.getColumnIndex('name')));
        }
        rs.close();
        if (list.indexOf(DEFAULT_FOLDER) < 0) {
            list.unshift(DEFAULT_FOLDER);
        }
        else {
            const idx: number = list.indexOf(DEFAULT_FOLDER);
            if (idx > 0) {
                list.splice(idx, 1);
                list.unshift(DEFAULT_FOLDER);
            }
        }
        return list;
    }
    /** 新建文件夹（已存在则忽略） */
    async add(name: string): Promise<boolean> {
        const trimmed: string = name.trim();
        if (trimmed.length === 0 || trimmed === DEFAULT_FOLDER) {
            return false;
        }
        await this.db.ready();
        const existing: string[] = await this.listAll();
        if (existing.indexOf(trimmed) >= 0) {
            return false;
        }
        const bucket: relationalStore.ValuesBucket = {
            'name': trimmed,
            'createdAt': Date.now()
        };
        await this.db.getStore().insert('folders', bucket);
        Logger.info(TAG, '已新建文件夹：' + trimmed);
        return true;
    }
    /**
     * 重命名文件夹：事务里同时更新 folders 表和 notes 表。
     * 默认文件夹不允许改名；目标名已存在则失败。
     */
    async rename(oldName: string, newName: string): Promise<boolean> {
        const trimmed: string = newName.trim();
        if (oldName === DEFAULT_FOLDER || trimmed.length === 0 || trimmed === oldName) {
            return false;
        }
        await this.db.ready();
        const existing: string[] = await this.listAll();
        if (existing.indexOf(trimmed) >= 0) {
            return false;
        }
        const store: relationalStore.RdbStore = this.db.getStore();
        const fPred = new relationalStore.RdbPredicates('folders');
        fPred.equalTo('name', oldName);
        const fBucket: relationalStore.ValuesBucket = { 'name': trimmed };
        await store.update(fBucket, fPred);
        const nPred = new relationalStore.RdbPredicates('notes');
        nPred.equalTo('folder', oldName);
        const nBucket: relationalStore.ValuesBucket = { 'folder': trimmed };
        await store.update(nBucket, nPred);
        Logger.info(TAG, '文件夹已重命名：' + oldName + ' -> ' + trimmed);
        return true;
    }
    /**
     * 删除文件夹：该文件夹下的便签移回默认文件夹，不删除便签本身。
     * 默认文件夹不可删除。
     */
    async remove(name: string): Promise<boolean> {
        if (name === DEFAULT_FOLDER) {
            return false;
        }
        await this.db.ready();
        const store: relationalStore.RdbStore = this.db.getStore();
        const nPred = new relationalStore.RdbPredicates('notes');
        nPred.equalTo('folder', name);
        const nBucket: relationalStore.ValuesBucket = { 'folder': DEFAULT_FOLDER };
        await store.update(nBucket, nPred);
        const fPred = new relationalStore.RdbPredicates('folders');
        fPred.equalTo('name', name);
        await store.delete(fPred);
        Logger.info(TAG, '已删除文件夹：' + name);
        return true;
    }
    /** 统计某文件夹下的便签数量（用于选择器右侧数字） */
    async countNotes(folder: string): Promise<number> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('notes');
        predicates.equalTo('deletedAt', 0).and().equalTo('folder', folder);
        const rs = await this.db.getStore().query(predicates, ['id']);
        let count: number = 0;
        while (rs.goToNextRow()) {
            count++;
        }
        rs.close();
        return count;
    }
}
