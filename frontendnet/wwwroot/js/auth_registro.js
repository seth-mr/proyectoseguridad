(() => {
    const clearPasswordFields = () => {
        document.querySelectorAll('input[type="password"]').forEach(input => {
            input.value = '';
        });
    };

    window.addEventListener('load', clearPasswordFields);
    window.addEventListener('pageshow', clearPasswordFields);
})();