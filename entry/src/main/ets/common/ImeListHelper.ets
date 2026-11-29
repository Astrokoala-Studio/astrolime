import { inputMethod } from '@kit.IMEKit';

export const ASTROLIME_BUNDLE = 'com.astrolime.harmony';

export interface ImeOptionItem {
  name: string;
  id: string;
  label: string;
  enabled: boolean;
}

export function resolveImeDisplayName(prop: inputMethod.InputMethodProperty): string {
  if (prop.label && prop.label.trim().length > 0) {
    return prop.label.trim();
  }
  const lower = (prop.name || '').toLowerCase();
  if (lower === 'com.huawei.hmos.inputmethod' || lower === 'com.huawei.ohos.inputmethod') {
    return '小艺输入法';
  }
  if (lower.includes('baidu')) {
    return '百度输入法';
  }
  if (lower.includes('iflytek')) {
    return '讯飞输入法';
  }
  if (lower.includes('wetype')) {
    return '微信输入法';
  }
  if (lower.includes('sogou') || lower.includes('sohu')) {
    return '搜狗输入法';
  }
  return prop.name || '未知输入法';
}

export async function queryAvailableOtherImes(): Promise<ImeOptionItem[]> {
  const setting = inputMethod.getSetting();
  let enabledList: Array<inputMethod.InputMethodProperty> = [];
  let allList: Array<inputMethod.InputMethodProperty> = [];

  try {
    enabledList = await setting.getInputMethods(true);
  } catch (_) {}

  try {
    allList = await setting.getAllInputMethods();
  } catch (_) {}

  const enabledKeys = new Set<string>();
  for (let i = 0; i < enabledList.length; i++) {
    const item = enabledList[i];
    enabledKeys.add(`${item.name}/${item.id}`);
  }

  const seen = new Set<string>();
  const result: ImeOptionItem[] = [];
  const merged = enabledList.concat(allList);

  for (let i = 0; i < merged.length; i++) {
    const item = merged[i];
    if (!item.name || item.name === ASTROLIME_BUNDLE) {
      continue;
    }
    const key = `${item.name}/${item.id}`;
    if (seen.has(key)) {
      continue;
    }
    seen.add(key);
    result.push({
      name: item.name,
      id: item.id ?? '',
      label: resolveImeDisplayName(item),
      enabled: enabledKeys.has(key)
    });
  }

  result.sort((a: ImeOptionItem, b: ImeOptionItem) => {
    const aCelia = a.name === 'com.huawei.hmos.inputmethod' || a.name === 'com.huawei.ohos.inputmethod' ? 1 : 0;
    const bCelia = b.name === 'com.huawei.hmos.inputmethod' || b.name === 'com.huawei.ohos.inputmethod' ? 1 : 0;
    if (aCelia !== bCelia) {
      return bCelia - aCelia;
    }
    if (a.enabled !== b.enabled) {
      return a.enabled ? -1 : 1;
    }
    return a.label.localeCompare(b.label);
  });

  return result;
}
