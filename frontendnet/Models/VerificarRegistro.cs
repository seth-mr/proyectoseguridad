using System.ComponentModel.DataAnnotations;

namespace frontendnet.Models;

public class VerificarRegistro
{
    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [EmailAddress(ErrorMessage = "El campo {0} no es correo valido.")]
    [StringLength(40, ErrorMessage = "El campo {0} no puede tener mas de {1} caracteres.")]
    [Display(Name = "Correo electronico")]
    public required string Email { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [RegularExpression("^[0-9]{5}$", ErrorMessage = "El codigo debe contener 5 digitos.")]
    [Display(Name = "Codigo de verificacion")]
    public required string Codigo { get; set; }
}