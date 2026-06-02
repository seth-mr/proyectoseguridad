$.validator.methods.email = function (value, element) {
    if (this.optional(element)) {
        return true;
    }

    const atChar = String.fromCharCode(64);
    const trimmedValue = value.trim();
    const parts = trimmedValue.split(atChar);

    if (parts.length !== 2) {
        return false;
    }

    const localPart = parts[0];
    const domainPart = parts[1];

    if (!localPart || !domainPart || domainPart.startsWith('.') || domainPart.endsWith('.')) {
        return false;
    }

    const domainSections = domainPart.split('.');
    const tld = domainSections[domainSections.length - 1];

    return domainSections.length >= 2
        && domainSections.every(section => section.length > 0)
        && tld.length >= 2;
};

var settings = {
    validClass: 'is-valid',
    errorClass: 'is-invalid',
    highlight: function (element, errorClass, validClass) {
        $(element).addClass(errorClass).removeClass(validClass);
    },
    unhighlight: function (element, errorClass, validClass) {
        if (!element.value.trim()) {
            $(element).removeClass(errorClass).removeClass(validClass);
            return;
        }

        $(element).removeClass(errorClass).addClass(validClass);
    }
};

$.validator.setDefaults(settings);
$.validator.unobtrusive.options = settings;