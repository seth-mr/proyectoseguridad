using System.ComponentModel.DataAnnotations;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Mvc;

namespace frontendnet.Models;

public class Producto
{
    [Display(Name = "Id")]
    public int? ProductoId { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    public required string Titulo { get; set; }

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [DataType(DataType.MultilineText)]
    public string Descripcion { get; set; } = "Sin descripción";

    [Required(ErrorMessage = "El campo {0} es obligatorio.")]
    [DataType(DataType.Currency)]
    [RegularExpression(@"^\d+(\.\d{2})?$", ErrorMessage = "El valor del campo debe ser un precio válido.")]
    [Range(typeof(decimal), "0.01", "99999999.99", ErrorMessage = "El campo {0} debe estar entre 0.01 y 99,999,999.99.")]
    [DisplayFormat(DataFormatString = "{0:C}", ApplyFormatInEditMode = false)]
    [Display(Name = "Precio")]
    public decimal Precio { get; set; }

    [Display(Name = "Portada")]
    public int? ArchivoId { get; set; }

    [Display(Name = "Eliminable")]
    public bool Protegida { get; set; } = false;

    [JsonPropertyName("stock")]
    public int? Stock { get; set; }

    [JsonPropertyName("cantidad")]
    public int? Cantidad { get; set; }

    [JsonPropertyName("existencias")]
    public int? Existencias { get; set; }

    [JsonPropertyName("disponibles")]
    public int? Disponibles { get; set; }

    [JsonPropertyName("inventario")]
    public int? Inventario { get; set; }

    [JsonPropertyName("unidadesDisponibles")]
    public int? UnidadesDisponibles { get; set; }

    public ICollection<Categoria>? Categorias { get; set; }

    public int ObtenerDisponibilidadMaxima()
    {
        return Math.Min(25, new[] { Stock, Cantidad, Existencias, Disponibles, Inventario, UnidadesDisponibles }
            .Where(valor => valor.HasValue && valor.Value > 0)
            .Select(valor => valor!.Value)
            .DefaultIfEmpty(25)
            .First());
    }
}