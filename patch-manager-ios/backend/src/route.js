export function isSafeRelativeRoute(value) {
  if (typeof value !== 'string') return false;
  const route = value.trim();
  if (!route || route.length > 1024) return false;
  if (route.startsWith('/') || route.includes('\\') || /[\u0000-\u001f]/.test(route)) return false;
  return route.split('/').every((segment) => segment.length > 0 && segment !== '.' && segment !== '..');
}
