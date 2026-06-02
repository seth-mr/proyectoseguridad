document.addEventListener('DOMContentLoaded', function () {
    const existingToast = document.getElementById('cart-toast');
    if (existingToast) {
        showBootstrapToast(existingToast);
    }

    const updateQuantityForms = document.querySelectorAll('.js-update-cart-quantity-form');
    updateQuantityForms.forEach(function (form) {
        const quantitySelect = form.querySelector('.js-cart-quantity-select');
        if (!quantitySelect) {
            return;
        }

        quantitySelect.addEventListener('change', function () {
            form.submit();
        });
    });

    const addToCartForms = document.querySelectorAll('.js-add-to-cart-form');
    addToCartForms.forEach(function (form) {
        form.addEventListener('submit', async function (event) {
            event.preventDefault();

            const submitButton = form.querySelector('button[type="submit"]');
            if (submitButton) {
                submitButton.disabled = true;
            }

            try {
                const response = await fetch(form.action, {
                    method: 'POST',
                    headers: {
                        'X-Requested-With': 'XMLHttpRequest'
                    },
                    body: new FormData(form)
                });

                if (!response.ok) {
                    throw new Error('No fue posible agregar el producto al carrito.');
                }

                showCartToast('Producto agregado al carrito.');
            }
            catch {
                showCartToast('No fue posible agregar el producto al carrito.', 'danger');
            }
            finally {
                if (submitButton) {
                    submitButton.disabled = false;
                }
            }
        });
    });
});

function showCartToast(message, variant) {
    const toastVariant = variant === 'danger' ? 'text-bg-danger' : 'text-bg-dark';
    const container = getToastContainer();
    const toastElement = document.createElement('div');
    toastElement.className = 'toast align-items-center ' + toastVariant + ' border-0 shadow';
    toastElement.setAttribute('role', 'status');
    toastElement.setAttribute('aria-live', 'polite');
    toastElement.setAttribute('aria-atomic', 'true');
    toastElement.setAttribute('data-bs-delay', '2500');
    toastElement.setAttribute('data-cart-toast', 'true');

    const content = document.createElement('div');
    content.className = 'd-flex';

    const body = document.createElement('div');
    body.className = 'toast-body';

    const icon = document.createElement('i');
    icon.className = 'bi bi-cart-check me-2';
    body.appendChild(icon);
    body.appendChild(document.createTextNode(message));

    const closeButton = document.createElement('button');
    closeButton.type = 'button';
    closeButton.className = 'btn-close btn-close-white me-2 m-auto';
    closeButton.setAttribute('data-bs-dismiss', 'toast');
    closeButton.setAttribute('aria-label', 'Cerrar');

    content.appendChild(body);
    content.appendChild(closeButton);
    toastElement.appendChild(content);

    container.appendChild(toastElement);
    showBootstrapToast(toastElement, function () {
        toastElement.remove();
    });
}

function getToastContainer() {
    const container = document.getElementById('cart-toast-container');
    if (!container) {
        throw new Error('No se encontro el contenedor de notificaciones del carrito.');
    }

    return container;
}

function showBootstrapToast(toastElement, onHidden) {
    const toast = new bootstrap.Toast(toastElement);
    if (onHidden) {
        toastElement.addEventListener('hidden.bs.toast', onHidden, { once: true });
    }

    toast.show();
}
