(function($) {

  // L'état de chaque ligne passe par des classes : les couleurs restent dans
  // app/assets/stylesheets/admin/call_session_date_overrides.sass

  var csrfToken = function() {
    var meta = document.querySelector('meta[name="csrf-token"]');
    return meta ? meta.getAttribute('content') : '';
  };

  var setError = function($container, text) {
    var $status = $container.find('.call-session-override-status');
    if (!$status.length) return;
    $status.text(text).addClass('call-session-override-status--error');
  };

  var showErrors = function($container, xhr) {
    var errors = (xhr.responseJSON && xhr.responseJSON.errors) || ['Erreur'];
    setError($container, errors.join(', '));
    toastr.error(errors.join(', '));
  };

  var setResetPersisted = function($container, persisted) {
    $container.find('.reset-call-session-override').toggleClass('reset-call-session-override--persisted', persisted);
  };

  var updateResetVisibility = function($container) {
    var $start = $container.find('.call-session-override-start');
    var $end = $container.find('.call-session-override-end');
    var $reset = $container.find('.reset-call-session-override');
    if (!$reset.length) return;
    var differs = $start.val() !== $container.data('sessionStart') || $end.val() !== $container.data('sessionEnd');
    $reset.toggle(differs);
  };

  var formatFr = function(date) {
    var dd = ('0' + date.getUTCDate()).slice(-2);
    var mm = ('0' + (date.getUTCMonth() + 1)).slice(-2);
    return dd + '/' + mm + '/' + date.getUTCFullYear();
  };

  var daysBefore = function(isoDate, days) {
    var parts = isoDate.split('-');
    var d = new Date(Date.UTC(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10)));
    d.setUTCDate(d.getUTCDate() - days);
    return formatFr(d);
  };

  // Le SMS part 3 jours avant le début de la plage ; la plage reste modifiable jusqu'à la veille.
  var updateDates = function($container) {
    var $row = $container.closest('tr');
    var startVal = $container.find('.call-session-override-start').val();
    $row.find('.call-session-override-sms-date').text(startVal ? daysBefore(startVal, 3) : '');
    $row.find('.call-session-override-modification-deadline').text(startVal ? daysBefore(startVal, 4) : '');
  };

  // Une plage personnalisée n'a pas d'étiquette ; réinitialisée, elle reprend celle de sa session.
  var setAlert = function($container, persisted) {
    var $row = $container.closest('tr');
    var label = $row.data('sessionAlertLabel');
    var shown = !persisted && !!label;
    $row.toggleClass('call-session-override-row--alert', shown);
    $row.find('.call-session-override-alert-tag').remove();
    if (shown) {
      $('<span class="status_tag call-session-override-alert-tag"></span>').text(label)
        .insertAfter($row.find('.call-session-override-modification-deadline'));
    }
  };

  var persistOverride = function($container, upsertUrl) {
    var $start = $container.find('.call-session-override-start');
    var $end = $container.find('.call-session-override-end');
    if (!$start.val() || !$end.val()) return;

    $.ajax({
      url: upsertUrl,
      type: 'POST',
      dataType: 'json',
      headers: { 'X-CSRF-Token': csrfToken() },
      data: {
        group_id: $container.data('groupId'),
        call_session: $container.data('callSession'),
        start_date: $start.val(),
        end_date: $end.val()
      }
    }).done(function() {
      setResetPersisted($container, true);
      updateDates($container);
      setAlert($container, true);
      toastr.success('Enregistré');
    }).fail(function(xhr) {
      showErrors($container, xhr);
    });
  };

  var resetOverride = function($container, resetUrl) {
    var $start = $container.find('.call-session-override-start');
    var $end = $container.find('.call-session-override-end');
    var sessionStart = $container.data('sessionStart');
    var sessionEnd = $container.data('sessionEnd');

    $.ajax({
      url: resetUrl,
      type: 'DELETE',
      dataType: 'json',
      headers: { 'X-CSRF-Token': csrfToken() },
      data: {
        group_id: $container.data('groupId'),
        call_session: $container.data('callSession')
      }
    }).done(function() {
      $start.val(sessionStart).attr('max', sessionEnd);
      $end.val(sessionEnd).attr('min', sessionStart);
      updateResetVisibility($container);
      updateDates($container);
      setResetPersisted($container, false);
      setAlert($container, false);
      toastr.success('Réinitialisé');
    }).fail(function(xhr) {
      showErrors($container, xhr);
    });
  };

  var init = function() {
    var $panel = $('.call-session-date-overrides-panel');
    if (!$panel.length) return;

    var upsertUrl = $panel.data('upsertUrl');
    var resetUrl = $panel.data('resetUrl');

    $panel.find('.call-session-override-range').each(function() {
      var $container = $(this);
      var $start = $container.find('.call-session-override-start');
      var $end = $container.find('.call-session-override-end');
      var $reset = $container.find('.reset-call-session-override');

      $start.on('click', function() { try { this.showPicker(); } catch(e) {} });
      $start.on('keydown', function(e) { e.preventDefault(); });
      $start.on('change', function() {
        $end.attr('min', $start.val());
        $end.attr('max', $end.val());
        updateResetVisibility($container);
        persistOverride($container, upsertUrl);
      });

      $end.on('click', function() { try { this.showPicker(); } catch(e) {} });
      $end.on('keydown', function(e) { e.preventDefault(); });
      $end.on('change', function() {
        $start.attr('min', $start.val());
        $start.attr('max', $end.val());
        updateResetVisibility($container);
        persistOverride($container, upsertUrl);
      });

      $reset.on('click', function(event) {
        event.preventDefault();
        resetOverride($container, resetUrl);
      });
    });
  };

  $(document).ready(init);

})(jQuery);
