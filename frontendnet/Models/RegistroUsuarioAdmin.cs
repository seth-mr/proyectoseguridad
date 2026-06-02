using System.ComponentModel.DataAnnotations;

namespace frontendnet.Models;

public class RegistroUsuarioAdmin
{
    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [StringLength(20, ErrorMessage = "El campo {0} no puede tener mas de {1} caracteres.")]
    [RegularExpression(@"^[A-Za-zÁÉÍÓÚáéíóúÑñ]+$", ErrorMessage = "El campo {0} solo permite letras, sin espacios ni simbolos.")]
    [Display(Name = "Nombre")]
    public required string Nombre { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [StringLength(20, ErrorMessage = "El campo {0} no puede tener mas de {1} caracteres.")]
    [RegularExpression(@"^[A-Za-zÁÉÍÓÚáéíóúÑñ]+$", ErrorMessage = "El campo {0} solo permite letras, sin espacios ni simbolos.")]
    [Display(Name = "Apellido")]
    public required string Apellido { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [EmailAddress(ErrorMessage = "El campo {0} no es correo valido.")]
    [StringLength(40, ErrorMessage = "El campo {0} no puede tener mas de {1} caracteres.")]
    [Display(Name = "Correo electronico")]
    public required string Email { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [MinLength(8, ErrorMessage = "El campo {0} debe tener un minimo de {1} caracteres.")]
    [StringLength(20, ErrorMessage = "El campo {0} no puede tener mas de {1} caracteres.")]
    [RegularExpression(@"^(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9\s]).+$", ErrorMessage = "La contrasena debe incluir al menos una mayuscula, un numero y un caracter especial.")]
    [DataType(DataType.Password)]
    [Display(Name = "Contrasena")]
    public required string Password { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [StringLength(20, ErrorMessage = "El campo {0} no puede tener mas de {1} caracteres.")]
    [DataType(DataType.Password)]
    [Display(Name = "Confirmar contrasena")]
    [Compare(nameof(Password), ErrorMessage = "La confirmacion de contrasena no coincide.")]
    public required string ConfirmPassword { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [Display(Name = "Rol")]
    public required string Rol { get; set; }
}
