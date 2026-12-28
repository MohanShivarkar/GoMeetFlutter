// LoveCloud Razorpay Checkout.js Web Bridge
// Supports Desktop Chrome/Edge, Android Chrome, iOS Safari, and Installed PWA
// with responsive viewport framing strictly while checkout is open.
(function () {
  var CHECKOUT_SRC = 'https://checkout.razorpay.com/v1/checkout.js';
  var ACTIVE_CLASS = 'lc-rzp-active';
  var loadPromise = null;
  var frameObserver = null;
  var isCheckoutOpen = false;

  function applyResponsiveFrameStyles() {
    var containers = document.querySelectorAll('.razorpay-container');
    if (!containers || !containers.length) return;
    var isMobile = window.innerWidth <= 520;

    containers.forEach(function (container) {
      if (!isCheckoutOpen) {
        container.classList.remove(ACTIVE_CLASS);
        return;
      }

      // Only activate responsive flex container if Razorpay has un-hidden it
      var inlineDisplay = (container.style && container.style.display || '').trim().toLowerCase();
      if (inlineDisplay === 'none') {
        container.classList.remove(ACTIVE_CLASS);
        return;
      }

      if (!container.classList.contains(ACTIVE_CLASS)) {
        container.classList.add(ACTIVE_CLASS);
      }

      var iframe = container.querySelector('iframe.razorpay-checkout-frame, iframe');
      if (iframe) {
        if (isMobile) {
          iframe.style.setProperty('width', '100vw', 'important');
          iframe.style.setProperty('max-width', '100vw', 'important');
          iframe.style.setProperty('min-height', '100dvh', 'important');
          iframe.style.setProperty('height', '100dvh', 'important');
          iframe.style.setProperty('max-height', '100dvh', 'important');
          iframe.style.setProperty('border-radius', '0px', 'important');
          iframe.style.setProperty('box-shadow', 'none', 'important');
        } else {
          iframe.style.setProperty('width', '440px', 'important');
          iframe.style.setProperty('max-width', 'calc(100vw - 32px)', 'important');
          iframe.style.setProperty('min-height', '0px', 'important');
          iframe.style.setProperty('height', 'min(90vh, 720px)', 'important');
          iframe.style.setProperty('max-height', 'calc(100dvh - 32px)', 'important');
          iframe.style.setProperty('border-radius', '20px', 'important');
          iframe.style.setProperty('box-shadow', '0 24px 64px rgba(0, 0, 0, 0.5)', 'important');
        }
      }
    });
  }

  function clearResponsiveFrameStyles() {
    isCheckoutOpen = false;
    var containers = document.querySelectorAll('.razorpay-container');
    if (containers && containers.length) {
      containers.forEach(function (container) {
        container.classList.remove(ACTIVE_CLASS);
      });
    }
  }

  function startFrameObserver() {
    isCheckoutOpen = true;
    applyResponsiveFrameStyles();
    if (!frameObserver && typeof MutationObserver !== 'undefined') {
      frameObserver = new MutationObserver(function () {
        if (isCheckoutOpen) {
          applyResponsiveFrameStyles();
        }
      });
      frameObserver.observe(document.body, {
        childList: true,
        subtree: true,
        attributes: true,
        attributeFilter: ['style'],
      });
    }
    window.addEventListener('resize', applyResponsiveFrameStyles);
  }

  function stopFrameObserver() {
    clearResponsiveFrameStyles();
    if (frameObserver) {
      frameObserver.disconnect();
      frameObserver = null;
    }
    window.removeEventListener('resize', applyResponsiveFrameStyles);
  }

  function ensureRazorpayLoaded() {
    if (typeof window.Razorpay === 'function') {
      return Promise.resolve();
    }
    if (loadPromise) {
      return loadPromise;
    }
    loadPromise = new Promise(function (resolve, reject) {
      var existing = document.querySelector('script[src^="https://checkout.razorpay.com/v1/checkout.js"]');
      var timer = setTimeout(function () {
        loadPromise = null;
        reject(new Error('Razorpay checkout timed out while loading. Please check your internet connection.'));
      }, 15000);

      function finishOk() {
        clearTimeout(timer);
        if (typeof window.Razorpay === 'function') {
          resolve();
        } else {
          loadPromise = null;
          reject(new Error('Razorpay checkout SDK did not initialize.'));
        }
      }

      function finishErr() {
        clearTimeout(timer);
        loadPromise = null;
        reject(new Error('Unable to load Razorpay Checkout. Please disable ad blockers or check your connection.'));
      }

      if (existing) {
        existing.addEventListener('load', finishOk, { once: true });
        existing.addEventListener('error', finishErr, { once: true });
        var poll = setInterval(function () {
          if (typeof window.Razorpay === 'function') {
            clearInterval(poll);
            finishOk();
          }
        }, 150);
        setTimeout(function () { clearInterval(poll); }, 15000);
        return;
      }

      var script = document.createElement('script');
      script.src = CHECKOUT_SRC;
      script.async = true;
      script.onload = finishOk;
      script.onerror = finishErr;
      document.head.appendChild(script);
    });
    return loadPromise;
  }

  window.LoveCloudRazorpay = {
    open: function (optionsJson, onSuccess, onError) {
      var parsed;
      try {
        parsed = typeof optionsJson === 'string' ? JSON.parse(optionsJson) : optionsJson;
      } catch (e) {
        if (typeof onError === 'function') {
          onError(1, 'Invalid Razorpay checkout options.');
        }
        return;
      }

      ensureRazorpayLoaded()
        .then(function () {
          var settled = false;
          var rzpOptions = {
            key: parsed.key || '',
            amount: parsed.amount,
            currency: parsed.currency || 'INR',
            name: parsed.name || 'LoveCloud',
            description: parsed.description || 'LoveCloud Payment',
            image: parsed.image || (window.location.origin + '/app/icons/Icon-192.png'),
            order_id: parsed.order_id || undefined,
            prefill: parsed.prefill || {},
            notes: parsed.notes || {},
            theme: {
              color: (parsed.theme && parsed.theme.color) || '#FF4458',
            },
            retry: {
              enabled: true,
              max_count: 2,
            },
            handler: function (response) {
              if (settled) return;
              settled = true;
              stopFrameObserver();
              if (typeof onSuccess === 'function') {
                onSuccess(
                  (response && response.razorpay_payment_id) || '',
                  (response && response.razorpay_order_id) || parsed.order_id || '',
                  (response && response.razorpay_signature) || ''
                );
              }
            },
            modal: {
              ondismiss: function () {
                if (settled) return;
                settled = true;
                stopFrameObserver();
                if (typeof onError === 'function') {
                  onError(2, 'Payment cancelled.');
                }
              },
              confirm_close: true,
              escape: true,
            },
          };

          if (!rzpOptions.order_id) {
            delete rzpOptions.order_id;
          }

          var rzp = new window.Razorpay(rzpOptions);
          rzp.on('payment.failed', function (resp) {
            if (settled) return;
            settled = true;
            stopFrameObserver();
            var err = (resp && resp.error) || {};
            var msg = err.description || err.reason || 'Payment failed. Please try again.';
            if (typeof onError === 'function') {
              onError(3, msg);
            }
          });
          startFrameObserver();
          rzp.open();
          setTimeout(applyResponsiveFrameStyles, 60);
          setTimeout(applyResponsiveFrameStyles, 250);
          setTimeout(applyResponsiveFrameStyles, 600);
        })
        .catch(function (err) {
          stopFrameObserver();
          if (typeof onError === 'function') {
            onError(1, (err && err.message) || 'Could not open Razorpay Checkout.');
          }
        });
    },
  };
})();
