(() => {
  const message = 'Vitrine officielle LS-PSYCHOPEDA : les inscriptions en ligne et les demandes via le site ne sont pas encore ouvertes. Les formulaires sont temporairement désactivés. La Direction communiquera la date d’ouverture.';
  const style = document.createElement('style');
  style.textContent = '.launch-status-banner{margin:1rem auto;padding:1rem 1.25rem;max-width:1100px;border:2px solid #e49a24;border-radius:12px;background:#fff8e9;color:#533500;font-weight:700;line-height:1.5}.launch-disabled-note{display:block;margin:.5rem 0;padding:.75rem;border-radius:8px;background:#fff8e9;color:#533500;font-weight:600}';
  document.head.append(style);
  const show = () => {
    const notice = document.createElement('div');
    notice.className = 'launch-status-banner';
    notice.setAttribute('role','status');
    notice.textContent = message;
    document.body.prepend(notice);
    document.querySelectorAll('form').forEach(form => {
      const note = document.createElement('p');
      note.className = 'launch-disabled-note';
      note.textContent = 'Formulaire désactivé temporairement : ouverture officielle non annoncée.';
      form.prepend(note);
      form.querySelectorAll('input,select,textarea,button').forEach(control => {
        control.disabled = true;
        control.setAttribute('aria-disabled','true');
      });
    });
  };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', show, { once:true });
  else show();
})();