// Configuração pública do Supabase. A chave publishable é própria para uso no navegador;
// a segurança dos dados depende das políticas RLS configuradas no banco.
window.supabaseClient = window.supabase.createClient(
  "https://kzrghlmncaenwvgcvinc.supabase.co",
  "sb_publishable_fbqa6sMElr6ZxVefefJ1qQ_beIzV2A4"
);
