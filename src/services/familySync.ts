type Row = { id: string }
export function changes(before: Row[], after: Row[]) {
  const old = new Map(before.map(row => [row.id, JSON.stringify(row)]))
  const kept = new Set(after.map(row => row.id))
  return {
    changed: after.filter(row => old.get(row.id) !== JSON.stringify(row)),
    removed: [...old.keys()].filter(id => !kept.has(id))
  }
}

export function visible(row: any, user: string, relationship: string) {
  if (!row) return false
  if (row.is_private || row.scope === 'personal' || row.data?.scope === 'personal') {
    return row.created_by_user_id ? row.created_by_user_id === user :
      !row.is_private && (row.data?.ownerId || row.data?.responsibleId) === relationship
  }
  return true
}
